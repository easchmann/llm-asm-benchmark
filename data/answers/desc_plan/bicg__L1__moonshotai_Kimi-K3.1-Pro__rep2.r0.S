.text
.globl bicg
.type bicg, @function
bicg:
    # Load the seventh argument before adjusting the stack pointer.
    movq    8(%rsp), %r10           # r10 = r

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              # Preserve m
    movq    %rsi, %rbp              # Rows remaining = n
    movq    %rdx, %r12              # Current A row
    movq    %rcx, %r13              # s
    movq    %r8,  %r14              # Current q element
    movq    %r9,  %r15              # p

    leaq    0(,%rdi,8), %r11         # M = 8*m, row stride in bytes
    andq    $-4, %rdi               # V = m rounded down to a multiple of 4
    shlq    $3, %rdi                # B = 8*V, vector/scalar boundary

    # Initialize every element of s to positive zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lzero_vectors:
    cmpq    %rdi, %rax
    jae     .Lzero_tail
    vmovups %ymm0, (%r13,%rax)
    addq    $32, %rax
    jmp     .Lzero_vectors

.Lzero_tail:
    cmpq    %r11, %rax
    jae     .Lrow_loop
    vmovsd  %xmm0, (%r13,%rax)
    addq    $8, %rax
    jmp     .Lzero_tail

    # Process one matrix row per iteration.
.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # Four-lane q accumulator
    xorl    %eax, %eax

.Lq_vectors:
    cmpq    %rdi, %rax
    jae     .Lq_reduce
    vmovups (%r12,%rax), %ymm1
    vmulpd  (%r15,%rax), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    jmp     .Lq_vectors

.Lq_reduce:
    # Reduce four lanes to one scalar sum.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lq_tail:
    cmpq    %r11, %rax
    jae     .Lq_store
    vmovsd  (%r12,%rax), %xmm1
    vmulsd  (%r15,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    jmp     .Lq_tail

.Lq_store:
    vmovsd  %xmm0, (%r14)

    # Update s[j] += r[i] * A[i][j] for this row.
    vbroadcastsd (%r10), %ymm2
    xorl    %eax, %eax

.Ls_vectors:
    cmpq    %rdi, %rax
    jae     .Ls_tail
    vmovups (%r12,%rax), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r13,%rax), %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax)
    addq    $32, %rax
    jmp     .Ls_vectors

.Ls_tail:
    cmpq    %r11, %rax
    jae     .Lrow_done
    vmovsd  (%r12,%rax), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r13,%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax)
    addq    $8, %rax
    jmp     .Ls_tail

.Lrow_done:
    addq    %r11, %r12              # Advance to the next A row
    addq    $8, %r14                # Advance q output pointer
    addq    $8, %r10                # Advance r input pointer
    decq    %rbp
    jnz     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
