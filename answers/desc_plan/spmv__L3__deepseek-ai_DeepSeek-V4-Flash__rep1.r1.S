.globl spmv
.text

spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments in callee-saved registers
    movq %rdi, %rbp      # nrows
    movq %rdx, %rbx      # rowptr
    movq %rcx, %r12      # col
    movq %r8,  %r13      # val
    movq %r9,  %r14      # x
    movq 8(%rsp), %r15   # y   (after pushes, return address at (%rsp) )

    xorq %rax, %rax      # row index i = 0

.Lrow_loop:
    cmpq %rbp, %rax
    jge .Ldone

    # i0 = rowptr[i]
    movq (%rbx,%rax,8), %rcx
    # i1 = rowptr[i+1]
    movq 8(%rbx,%rax,8), %rdx

    cmpq %rcx, %rdx
    je .Lempty_row

    # k = i0
    movq %rcx, %r11

    # accumulator (vector) = 0.0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1   # will hold product sum

    # main vector loop: process 4 at a time
    leaq -3(%rdx), %r10          # r10 = i1 - 3
.Lvec_loop:
    cmpq %r10, %r11
    jg .Lvec_done

    # load 4 val[k..k+3]
    vmovupd (%r13,%r11,8), %ymm2
    # load 4 col[k..k+3] as 64-bit integers (gather indices)
    vmovupd (%r12,%r11,8), %ymm3
    # gather 4 x[col] using 64-bit indices in ymm3
    vpgatherqq %ymm3, (%r14,%ymm3,8), %ymm4

    # multiply and accumulate
    vmulpd %ymm2, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    addq $4, %r11
    jmp .Lvec_loop

.Lvec_done:
    # reduce ymm1 to scalar in xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

    # scalar tail
.Ltail_loop:
    cmpq %rdx, %r11
    jge .Ltail_done
    # load val[k], col[k]
    movq (%r12,%r11,8), %r10
    movsd (%r13,%r11,8), %xmm2
    mulsd (%r14,%r10,8), %xmm2
    addsd %xmm2, %xmm0
    incq %r11
    jmp .Ltail_loop

.Ltail_done:
    # store result in y[i]
    movsd %xmm0, (%r15,%rax,8)
    jmp .Lrow_next

.Lempty_row:
    movq $0, (%r15,%rax,8)

.Lrow_next:
    incq %rax
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
