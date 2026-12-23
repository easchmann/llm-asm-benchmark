# jacobi1d: 5-point (3-point) 1D Jacobi stencil, two sweeps per timestep.
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# for (t = 0; t < tsteps; t++) {
#     for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#     for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
# }
#
# AT&T syntax, System V ABI, SSE2 + AVX/AVX2 only (no AVX-512).
# Inner loops are vectorized 4 doubles at a time (vmovupd/vaddpd/vmulpd),
# with a scalar tail for the remainder (n-2) % 4 elements.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    push    %rbx                        # callee-saved regs used below
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14                  # r14 = tsteps
    mov     %rsi, %r15                  # r15 = n
    mov     %rdx, %r13                  # r13 = A
    mov     %rcx, %rbx                  # rbx = B

    vmovapd .Lthird(%rip), %ymm5       # ymm5 = { 1.0/3.0 x 4 } (also xmm5 = 1/3)

    xor     %r12d, %r12d                # t = 0

.Ltime_loop:
    # ---------------- B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----------------
    lea     8(%r13), %rdi               # rdi -> &A[1]
    lea     8(%rbx), %rsi               # rsi -> &B[1]
    mov     %r15, %rbp
    sub     $2, %rbp                    # rbp = number of interior elements (n-2)

.Lb_vec:
    cmp     $4, %rbp
    jl      .Lb_tail
    vmovupd -8(%rdi), %ymm0             # A[i-1 .. i+2]
    vmovupd  (%rdi), %ymm1              # A[i   .. i+3]
    vmovupd  8(%rdi), %ymm2             # A[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm5, %ymm0, %ymm0
    vmovupd  %ymm0, (%rsi)              # B[i .. i+3]
    add      $32, %rdi
    add      $32, %rsi
    sub      $4, %rbp
    jmp      .Lb_vec

.Lb_tail:
    test    %rbp, %rbp
    jle     .La_head
.Lb_scal:
    vmovsd  -8(%rdi), %xmm0             # A[i-1]
    vaddsd   (%rdi), %xmm0, %xmm0       # + A[i]
    vaddsd   8(%rdi), %xmm0, %xmm0      # + A[i+1]
    vmulsd   %xmm5, %xmm0, %xmm0        # * (1/3)
    vmovsd   %xmm0, (%rsi)              # B[i]
    add     $8, %rdi
    add     $8, %rsi
    dec     %rbp
    jnz     .Lb_scal

    # ---------------- A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----------------
.La_head:
    lea     8(%rbx), %rdi               # rdi -> &B[1]  (source)
    lea     8(%r13), %rsi               # rsi -> &A[1]  (destination)
    mov     %r15, %rbp
    sub     $2, %rbp                    # rbp = n-2

.La_vec:
    cmp     $4, %rbp
    jl      .La_tail
    vmovupd -8(%rdi), %ymm0             # B[i-1 .. i+2]
    vmovupd  (%rdi), %ymm1              # B[i   .. i+3]
    vmovupd  8(%rdi), %ymm2             # B[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm5, %ymm0, %ymm0
    vmovupd  %ymm0, (%rsi)              # A[i .. i+3]
    add      $32, %rdi
    add      $32, %rsi
    sub      $4, %rbp
    jmp      .La_vec

.La_tail:
    test    %rbp, %rbp
    jle     .Lnext_t
.La_scal:
    vmovsd  -8(%rdi), %xmm0             # B[i-1]
    vaddsd   (%rdi), %xmm0, %xmm0       # + B[i]
    vaddsd   8(%rdi), %xmm0, %xmm0      # + B[i+1]
    vmulsd   %xmm5, %xmm0, %xmm0        # * (1/3)
    vmovsd   %xmm0, (%rsi)              # A[i]
    add     $8, %rdi
    add     $8, %rsi
    dec     %rbp
    jnz     .La_scal

.Lnext_t:
    dec     %r14
    jnz     .Ltime_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  32
.Lthird:
    .quad   0x3fd5555555555555          # 1.0 / 3.0 (double), replicated x4
    .quad   0x3fd5555555555555
    .quad   0x3fd5555555555555
    .quad   0x3fd5555555555555
