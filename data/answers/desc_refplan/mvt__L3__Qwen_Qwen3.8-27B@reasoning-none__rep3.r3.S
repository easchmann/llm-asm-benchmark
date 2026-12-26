.text
.globl mvt
.type mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    # y_2 in r8, A in r9

    cmpq    $4, %r12
    jl      .Lscalar_only

    # n & -4
    movq    %r12, %rax
    andq    $-4, %rax
    movq    %rax, %rbx           # rbx = n & -4

.Lrow_loop:
    movq    $0, %r10            # r10 = row i
    cmpq    %r12, %r10
    jge     .Lend_vector

    # broadcast y_2[i]
    vmovsd  (%r8, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm3

    # accumulator for dot product
    vpxor   %ymm2, %ymm2, %ymm2

    # vector inner loop over j
    movq    $0, %rcx
.Lvec_inner:
    cmpq    %rbx, %rcx
    jge     .Lvec_inner_done

    # row base = A + i*n*8
    movq    %r12, %rax
    imulq   %r10, %rax
    leaq    (%r9, %rax, 8), %rax
    leaq    (%rax, %rcx, 8), %rax   # &A[i][j]

    vmovupd (%rax), %ymm0
    vmovupd (%r15, %rcx, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmulpd  %ymm3, %ymm0, %ymm4
    vmovupd (%r14, %rcx, 8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14, %rcx, 8)

    addq    $32, %rcx
    jmp     .Lvec_inner

.Lvec_inner_done:
    # reduce ymm2
    vextractf128 $0, %ymm2, %xmm1   # [a0, a1]
    vextractf128 $1, %ymm2, %xmm0   # [a2, a3]
    vaddpd   %xmm0, %xmm1, %xmm1   # [a0+a2, a1+a3]
    vpermilpd $0x5, %xmm1, %xmm0   # [a1+a3, a0+a2]
    vaddsd   %xmm1, %xmm0, %xmm0   # low = total

    # scalar tail
    movq    %rbx, %rcx
.Lscalar_tail:
    cmpq    %r12, %rcx
    jge     .Lrow_done

    # &A[i][rcx]
    movq    %r12, %rax
    imulq   %r10, %rax
    leaq    (%r9, %rax, 8), %rax
    leaq    (%rax, %rcx, 8), %rax

    vmovsd  (%rax), %xmm1
    vmovsd  (%r15, %rcx, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # x2[rcx] += A[i][rcx] * y_2[i]
    vmovsd  (%rax), %xmm1
    vmovsd  (%r8, %r10, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  (%r14, %rcx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14, %rcx, 8)

    addq    $1, %rcx
    jmp     .Lscalar_tail

.Lrow_done:
    vaddsd  (%r13, %r10, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %r10, 8)

    addq    $1, %r10
    cmpq    %r12, %r10
    jl      .Lrow_loop

.Lend_vector:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lscalar_only:
    movq    $0, %r10
.Lscalar_row:
    cmpq    %r12, %r10
    jge     .Ldone
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    $0, %rcx
.Lscalar_col:
    cmpq    %r12, %rcx
    jge     .Lscalar_row_done

    movq    %r12, %rax
    imulq   %r10, %rax
    leaq    (%r9, %rax, 8), %rax
    leaq    (%rax, %rcx, 8), %rax

    vmovsd  (%rax), %xmm1
    vmovsd  (%r15, %rcx, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rax), %xmm1
    vmovsd  (%r8, %r10, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  (%r14, %rcx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14, %rcx, 8)

    addq    $1, %rcx
    jmp     .Lscalar_col

.Lscalar_row_done:
    vaddsd  (%r13, %r10, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %r10, 8)
    addq    $1, %r10
    jmp     .Lscalar_row

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mvt, .-mvt
