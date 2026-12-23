# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# for (long t = 0; t < tsteps; t++) {
#     for (long i = 1; i < n - 1; i++)
#         B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
#     for (long i = 1; i < n - 1; i++)
#         A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
# }
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Leaf function: no calls, no stack frame.
# Uses AVX (vaddpd / vdivpd / vmovupd / vbroadcastsd) for the main loop and
# SSE2 scalar ops for the tail, so results are bit-identical to the scalar
# reference (true division by 3.0, no reciprocal tricks).

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# Register usage:
#   rbx = base of A (callee-saved)
#   r12 = base of B (callee-saved)
#   r13 = remaining time-step count (callee-saved)
#   rsi = n (kept intact across the whole call)
#   r8  = running pointer to src[i-1]
#   r9  = running pointer to dst[i]
#   rcx = vector iteration countdown
#   r10 = scalar-tail iteration countdown
#   ymm0 = accumulator, ymm1..3 = the three unaligned source loads
#   ymm5 = broadcast 3.0 (low lane doubles as scalar divisor)

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %r13              # tsteps
    mov     %rdx, %rbx              # A
    mov     %rcx, %r12              # B

    vbroadcastsd .Lc3(%rip), %ymm5   # ymm5 = 3.0 in all lanes

    test    %r13, %r13
    jz      .Ldone                  # defensive: tsteps == 0

.Louter:
    # ---------------- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 -----
    # src = A (rbx), dst = B (r12); first interior element at dst+8.
    mov     %rbx, %r8               # r8 -> A[0]   (src[i-1] for i = 1)
    lea     8(%r12), %r9            # r9 -> B[1]

    mov     %rsi, %r10
    sub     $2, %r10                # r10 = n-2 = total interior elements

    cmp     $6, %rsi
    jb      .Lp1sc                  # n < 6: no full vector, all scalar

    # Vector count k = floor((n-6)/4) + 1
    mov     %rsi, %rcx
    sub     $6, %rcx
    shr     $2, %rcx
    inc     %rcx
    # Tail count = (n-2) - 4k = (n-6) mod 4 = (n-2) & 3
    and     $3, %r10

.Lp1v:
    vmovupd (%r8), %ymm1            # src[i-1 .. i+2]
    vmovupd 8(%r8), %ymm2           # src[i   .. i+3]
    vmovupd 16(%r8), %ymm3          # src[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)            # dst[i .. i+3]
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Lp1v

    jmp     .Lp1tail
.Lp1sc:
    # r10 already = n-2 (full interior as scalar); empty for n <= 2.

.Lp1tail:
    test    %r10, %r10
    jle     .Lp1done                # 0..3 elements remain (or none at all)
.Lp1s:
    movsd   (%r8), %xmm0            # src[i-1]
    addsd   8(%r8), %xmm0           # + src[i]
    addsd   16(%r8), %xmm0          # + src[i+1]
    divsd   %xmm5, %xmm0            # / 3.0
    movsd   %xmm0, (%r9)            # dst[i]
    add     $8, %r8
    add     $8, %r9
    dec     %r10
    jnz     .Lp1s

.Lp1done:
    # ---------------- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 -----
    # src = B (r12), dst = A (rbx)
    mov     %r12, %r8               # r8 -> B[0]
    lea     8(%rbx), %r9            # r9 -> A[1]

    mov     %rsi, %r10
    sub     $2, %r10

    cmp     $6, %rsi
    jb      .Lp2sc

    mov     %rsi, %rcx
    sub     $6, %rcx
    shr     $2, %rcx
    inc     %rcx
    and     $3, %r10

.Lp2v:
    vmovupd (%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vmovupd 16(%r8), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Lp2v

    jmp     .Lp2tail
.Lp2sc:

.Lp2tail:
    test    %r10, %r10
    jle     .Lp2done
.Lp2s:
    movsd   (%r8), %xmm0
    addsd   8(%r8), %xmm0
    addsd   16(%r8), %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %r10
    jnz     .Lp2s

.Lp2done:
    dec     %r13
    jnz     .Louter

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    # .size must be evaluated while '.'
    # still refers to the .text section (it appears before the .rodata
    # section switch below), otherwise the expression is not constant.
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lc3:
    .double 3.0
