# jacobi2d(tsteps, n, A, B) - 5-point Jacobi stencil, both half-steps per
# time step (B <- A, then A <- B).  Vectorized 4 doubles per iteration
# with AVX, scalar remainder.  Sums are evaluated in exactly the same
# order as the reference C loop, so results are bitwise identical.

    .section .rodata
    .align 16
.LC0:
    .double 0.2                     # multiplicative constant

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .align  16
jacobi2d:
    # System V AMD64: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r12              # r12 = source matrix (A)
    mov     %rcx, %r13              # r13 = destination matrix (B)
    mov     %rsi, %r14              # r14 = n
    mov     %rsi, %r15
    shl     $3, %r15                # r15 = 8*n = row stride in bytes
    vbroadcastsd .LC0(%rip), %ymm15    # ymm15 = 0.2 in all lanes

.Ltimestep:
    mov     $2, %rbp                # two half-steps per time step

.Lpass:
    # Row pointers for i = 1: source rows i-1, i, i+1 and dest row i,
    # all offset to column j = 1 (the first interior column).
    lea     8(%r12), %r8            # r8  = src row (i-1), col 1
    lea     8(%r12,%r15), %r9       # r9  = src row  i   , col 1
    lea     8(%r12,%r15,2), %r10    # r10 = src row (i+1), col 1
    lea     8(%r13,%r15), %r11      # r11 = dst row  i   , col 1

    mov     %r14, %rdx
    sub     $2, %rdx                # number of interior rows = n-2

.Lrow:
    mov     %r14, %rbx
    sub     $2, %rbx                # number of interior columns = n-2

.Lvloop:                            # process 4 columns per iteration
    cmp     $4, %rbx
    jl      .Ltail
    vmovupd (%r9), %ymm0             # center: src[i][j .. j+3]
    vaddpd  -8(%r9), %ymm0, %ymm0    # + src[i][j-1 .. j+2]  (left)
    vaddpd  8(%r9), %ymm0, %ymm0     # + src[i][j+1 .. j+4]  (right)
    vaddpd  (%r10), %ymm0, %ymm0     # + src[i+1][j .. j+3]  (down)
    vaddpd  (%r8), %ymm0, %ymm0      # + src[i-1][j .. j+3]  (up)
    vmulpd  %ymm15, %ymm0, %ymm0     # * 0.2
    vmovupd %ymm0, (%r11)            # dst[i][j .. j+3]
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    sub     $4, %rbx
    jmp     .Lvloop

.Ltail:                             # handle remaining 1..3 columns
    test    %rbx, %rbx
    jz      .Lrowdone
    vmovsd  (%r9), %xmm0             # src[i][j]
    vaddsd  -8(%r9), %xmm0, %xmm0    # + left
    vaddsd  8(%r9), %xmm0, %xmm0     # + right
    vaddsd  (%r10), %xmm0, %xmm0     # + (i+1) row
    vaddsd  (%r8), %xmm0, %xmm0      # + (i-1) row
    vmulsd  %xmm15, %xmm0, %xmm0     # * 0.2
    vmovsd  %xmm0, (%r11)
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    dec     %rbx
    jnz     .Ltail

.Lrowdone:
    add     %r15, %r8                # advance all row pointers by
    add     %r15, %r9                # one row (8*n bytes)
    add     %r15, %r10
    add     %r15, %r11
    dec     %rdx
    jnz     .Lrow

    # Swap source/destination roles for the second half-step:
    # pass 1: B <- A (r12=A, r13=B), pass 2: A <- B (r12=B, r13=A).
    # After both passes the pointers are back in their original roles.
    mov     %r12, %rax
    mov     %r13, %r12
    mov     %rax, %r13
    dec     %rbp
    jnz     .Lpass

    dec     %rdi                     # next time step
    jnz     .Ltimestep

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   jacobi2d, .-jacobi2d
