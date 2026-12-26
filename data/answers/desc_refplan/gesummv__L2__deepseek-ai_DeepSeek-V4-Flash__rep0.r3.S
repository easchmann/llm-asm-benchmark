    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: n in rdi, alpha in xmm0, beta in xmm1,
    # A in rsi, B in rdx, tmp in rcx, x in r8, y in r9

    # Save callee-saved registers we use
    pushq   %r12
    pushq   %r13

    # rax = n & -4  (number of columns for vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # r13 = 8*n = row stride in bytes
    movq    %rdi, %r13
    shlq    $3, %r13

    # r10 = row index i
    xorq    %r10, %r10

.Lrow_loop:
    cmpq    %rdi, %r10
    jae     .Ldone

    # Clear accumulators: ymm2 = A-acc, ymm3 = B-acc
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Vector loop over columns j = 0..rax-1, step 4
    xorq    %r12, %r12          # j = 0
.Lvec_loop:
    cmpq    %rax, %r12
    jge     .Lscalar_tail

    vmovupd (%r8,%r12,8), %ymm4       # x[j..j+3]

    # A row[j..j+3] * x[j..j+3]
    vmovupd (%rsi,%r12,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # B row[j..j+3] * x[j..j+3]
    vmovupd (%rdx,%r12,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r12
    jmp     .Lvec_loop

.Lscalar_tail:
    # Reduce ymm2 to scalar in xmm2 (A-sum)
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # Reduce ymm3 to scalar in xmm3 (B-sum)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    # Scalar tail loop for remaining columns j = rax..n-1
    movq    %rax, %r12           # j = rax
.Lscalar_tail_loop:
    cmpq    %rdi, %r12
    jge     .Lstore_row

    movsd   (%rsi,%r12,8), %xmm4
    mulsd   (%r8,%r12,8), %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%rdx,%r12,8), %xmm4
    mulsd   (%r8,%r12,8), %xmm4
    addsd   %xmm4, %xmm3

    incq    %r12
    jmp     .Lscalar_tail_loop

.Lstore_row:
    # tmp[i] = A-sum
    movsd   %xmm2, (%rcx,%r10,8)

    # y[i] = alpha*A-sum + beta*B-sum
    vmovsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%r9,%r10,8)

    # Advance A and B pointers to next row
    addq    %r13, %rsi
    addq    %r13, %rdx

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    ret
    .size gesummv, .-gesummv
