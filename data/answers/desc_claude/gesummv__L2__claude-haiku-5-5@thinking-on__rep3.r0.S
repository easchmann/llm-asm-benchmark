# gesummv: y = alpha*A*x + beta*B*x
# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV arguments: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
#
# One pass over the rows: for each row i, compute a = dot(A[i,:], x) and
# b = dot(B[i,:], x) together, store tmp[i] = a, and y[i] = alpha*a + beta*b.

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vmovapd %xmm0, %xmm14           # alpha
    vmovapd %xmm1, %xmm15           # beta

    mov     %rdi, %rbx              # rbx = n
    test    %rbx, %rbx
    jle     .Ldone

    mov     %rbx, %r12
    shl     $3, %r12                # r12 = row stride in bytes (n*8)
    mov     %rbx, %r13
    and     $-4, %r13               # r13 = n rounded down to multiple of 4
    xor     %r14, %r14              # r14 = i = 0

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator for A row . x
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator for B row . x
    xor     %r15, %r15              # r15 = k = 0

.Lvec:
    cmp     %r13, %r15
    jge     .Lvecdone
    vmovupd (%r8,%r15,8), %ymm2     # x[k..k+3]
    vmulpd  (%rsi,%r15,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  (%rdx,%r15,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $4, %r15
    jmp     .Lvec

.Lvecdone:
    # Horizontal reduction of ymm0 -> low lane of xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Horizontal reduction of ymm1 -> low lane of xmm1
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

.Ltail:
    cmp     %rbx, %r15
    jge     .Ltaildone
    vmovsd  (%r8,%r15,8), %xmm2     # x[k]
    vmulsd  (%rsi,%r15,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  (%rdx,%r15,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    inc     %r15
    jmp     .Ltail

.Ltaildone:
    vmovsd  %xmm0, (%rcx)           # tmp[i] = a
    vmulsd  %xmm14, %xmm0, %xmm0    # alpha * a
    vmulsd  %xmm15, %xmm1, %xmm1    # beta * b
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)            # y[i] = alpha*a + beta*b

    add     %r12, %rsi              # next row of A
    add     %r12, %rdx              # next row of B
    add     $8, %rcx                # next tmp element
    add     $8, %r9                 # next y element
    inc     %r14
    cmp     %rbx, %r14
    jl      .Lrow

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
