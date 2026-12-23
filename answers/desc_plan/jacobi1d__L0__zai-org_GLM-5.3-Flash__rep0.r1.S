# jacobi1d - 1D Jacobi stencil, AVX2 implementation
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# for (long t = 0; t < tsteps; t++) {
#     for (long i = 1; i < n - 1; i++)
#         B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
#     for (long i = 1; i < n - 1; i++)
#         A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
# }
#
# Register assignment:
#   r15 = tsteps (time loop counter, counts down)
#   r12 = n
#   rbx = A base pointer
#   r13 = B base pointer
#   r14 = current element index i (always valid: initialized to 1
#         unconditionally at the start of each inner loop, so that a
#         skipped vector loop cannot leave a garbage index behind)
#   r10 = number of full 4-double vectors, rax = remainder count (0..3)
#   rcx, r11 = loop scratch counters
#   ymm15 = broadcast 3.0

    .text
    .globl jacobi1d
    .align 16
jacobi1d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # tsteps
    mov %rsi, %r12          # n
    mov %rdx, %rbx          # A
    mov %rcx, %r13          # B

    vbroadcastsd .Lthree(%rip), %ymm15

    # defensive: if n < 3 there are no interior elements; leave arrays untouched
    cmp $3, %r12
    jl .Lepi

    lea -2(%r12), %rax      # k = n - 2 (number of interior elements), k >= 1
    mov %rax, %r10
    shr $2, %r10            # v = k >> 2  (full 4-wide vectors)
    and $3, %rax            # r = k & 3   (scalar tail elements)

.Ltstep:
    # ---------------- inner loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----
    mov $1, %r14            # i = 1 (set unconditionally, before the skip check)
    mov %r10, %rcx
    test %rcx, %rcx
    jz .Lskip_v1
.Lv1:
    vmovupd -8(%rbx,%r14,8), %ymm3      # A[i-1 .. i+2]
    vmovupd  0(%rbx,%r14,8), %ymm4      # A[i   .. i+3]
    vaddpd  %ymm4, %ymm3, %ymm0
    vmovupd  8(%rbx,%r14,8), %ymm5      # A[i+1 .. i+4]
    vaddpd  %ymm5, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r13,%r14,8)       # B[i .. i+3]
    add $4, %r14
    dec %rcx
    jnz .Lv1
.Lskip_v1:
    # scalar tail (r elements, i = 1 + 4*v; %r14 is always valid here)
    mov %rax, %r11
    test %r11, %r11
    jz .Lskip_s1
.Ls1:
    vmovsd -8(%rbx,%r14,8), %xmm3        # A[i-1]
    vaddsd  0(%rbx,%r14,8), %xmm3, %xmm3 # + A[i]
    vaddsd  8(%rbx,%r14,8), %xmm3, %xmm4 # xmm4 = ... + A[i+1]
    vdivsd  %xmm15, %xmm4, %xmm4         # / 3.0
    vmovsd  %xmm4, 0(%r13,%r14,8)        # B[i]
    inc %r14
    dec %r11
    jnz .Ls1
.Lskip_s1:

    # ---------------- inner loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----
    mov $1, %r14            # i = 1 (set unconditionally, before the skip check)
    mov %r10, %rcx
    test %rcx, %rcx
    jz .Lskip_v2
.Lv2:
    vmovupd -8(%r13,%r14,8), %ymm3      # B[i-1 .. i+2]
    vmovupd  0(%r13,%r14,8), %ymm4      # B[i   .. i+3]
    vaddpd  %ymm4, %ymm3, %ymm0
    vmovupd  8(%r13,%r14,8), %ymm5      # B[i+1 .. i+4]
    vaddpd  %ymm5, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rbx,%r14,8)       # A[i .. i+3]
    add $4, %r14
    dec %rcx
    jnz .Lv2
.Lskip_v2:
    # scalar tail (r elements, i = 1 + 4*v; %r14 is always valid here)
    mov %rax, %r11
    test %r11, %r11
    jz .Lskip_s2
.Ls2:
    vmovsd -8(%r13,%r14,8), %xmm3        # B[i-1]
    vaddsd  0(%r13,%r14,8), %xmm3, %xmm3 # + B[i]
    vaddsd  8(%r13,%r14,8), %xmm3, %xmm4 # xmm4 = ... + B[i+1]
    vdivsd  %xmm15, %xmm4, %xmm4         # / 3.0
    vmovsd  %xmm4, 0(%rbx,%r14,8)        # A[i]
    inc %r14
    dec %r11
    jnz .Ls2
.Lskip_s2:

    dec %r15
    jnz .Ltstep

.Lepi:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
    .align 32
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
