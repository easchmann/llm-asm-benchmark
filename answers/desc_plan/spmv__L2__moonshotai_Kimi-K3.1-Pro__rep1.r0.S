    .text
    .p2align 4
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # y was at 8(%rsp) on entry; five pushes move it to 48(%rsp).
    movq    48(%rsp), %rbx

    movq    %rdi, %r12             # Rows remaining.
    movq    %rdx, %r13             # rowptr cursor.
    movq    %rcx, %r14             # col base.
    movq    %r8,  %r15             # val base.
                                    # %r9 remains the x base.

    testq   %r12, %r12
    jz      .Ldone

.Lrow_loop:
    movq    0(%r13), %rax          # start = rowptr[i]
    movq    8(%r13), %rcx          # end = rowptr[i+1]
    subq    %rax, %rcx             # Nonzeros remaining in this row.

    leaq    (%r14,%rax,8), %r10    # &col[start]
    leaq    (%r15,%rax,8), %r11    # &val[start]

    vxorpd  %ymm0, %ymm0, %ymm0    # Four partial sums.

.Lvector_loop:
    cmpq    $4, %rcx
    jb      .Lreduce

    vmovdqu (%r10), %ymm1          # Four 64-bit column indices.
    vmovupd (%r11), %ymm3          # Four matrix values.

    # The gather clears its mask, so recreate an all-active mask each time.
    vpcmpeqd %ymm4, %ymm4, %ymm4
    vgatherqpd %ymm4, (%r9,%ymm1,8), %ymm2

    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lvector_loop

.Lreduce:
    # Add lanes 2,3 to lanes 0,1, then add the two remaining doubles.
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

.Lscalar_tail:
    testq   %rcx, %rcx
    jz      .Lstore

    movq    0(%r10), %rax
    vmovsd  0(%r11), %xmm1
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jmp     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, 0(%rbx)

    addq    $8, %r13
    addq    $8, %rbx
    decq    %r12
    jnz     .Lrow_loop

.Ldone:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
