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
    vbroadcastsd .LC0(%rip), %ymm15 # ymm15 = 0.2 in all lanes

.Ltimestep:
    mov     $2, %rbp                # two half-steps per time step

.Lpass:
    # Pass pointers are recomputed for every row from the matrix bases
    # and the row index, so no column offset can leak across rows.
    mov     $1, %rbx                # rbx = row index i, starting at 1
    mov     %r14, %rdx
    sub     $2, %rdx                # rdx = number of interior rows = n-2

.Lrow:
    mov     %rbx, %rax
    imul    %r15, %rax              # rax = i * (8*n) = row i offset in bytes
    lea     (%r12,%rax,1), %r9      # r9  = src row i, col 0
    lea     (%r13,%rax,1), %r10     # r10 = dst row i, col 0
    add     $8, %r9                 # src row i, col 1 (first interior column)
    add     $8, %r10                # dst row i, col 1
    lea     (%r9,%r15,1), %r11      # r11 = src row (i+1), col 1
    mov     %r9, %rsi
    sub     %r15, %rsi              # rsi = src row (i-1), col 1
    mov     %r14, %rcx
    sub     $2, %rcx                # rcx = number of interior columns = n-2

.Lvloop:                            # process 4 columns per iteration
    cmp     $4, %rcx
    jl      .Ltail
    vmovupd (%r9), %ymm0            # center: src[i][j .. j+3]
    vaddpd  -8(%r9), %ymm0, %ymm0   # + src[i][j-1 .. j+2]  (left)
    vaddpd  8(%r9), %ymm0, %ymm0    # + src[i][j+1 .. j+4]  (right)
    vaddpd  (%r11), %ymm0, %ymm0    # + src[i+1][j .. j+3]  (down)
    vaddpd  (%rsi), %ymm0, %ymm0    # + src[i-1][j .. j+3]  (up)
    vmulpd  %ymm15, %ymm0, %ymm0    # * 0.2
    vmovupd %ymm0, (%r10)           # dst[i][j .. j+3]
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lvloop

.Ltail:                             # handle remaining 0..3 columns
    test    %rcx, %rcx
    jz      .Lrowdone               # remainder was a multiple of 4
    vmovsd  (%r9), %xmm0            # src[i][j]
    vaddsd  -8(%r9), %xmm0, %xmm0   # + left
    vaddsd  8(%r9), %xmm0, %xmm0    # + right
    vaddsd  (%r11), %xmm0, %xmm0    # + (i+1) row
    vaddsd  (%rsi), %xmm0, %xmm0    # + (i-1) row
    vmulsd  %xmm15, %xmm0, %xmm0    # * 0.2
    vmovsd  %xmm0, (%r10)
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    add     $8, %rsi
    dec     %rcx
    jnz     .Ltail

.Lrowdone:
    inc     %rbx                    # next row i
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

    dec     %rdi                    # next time step
    jnz     .Ltimestep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   jacobi2d, .-jacobi2d
