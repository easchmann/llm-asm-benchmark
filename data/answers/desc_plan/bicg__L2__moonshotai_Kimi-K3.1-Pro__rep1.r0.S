    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Load the seventh argument before changing the stack pointer.
    movq    8(%rsp), %r11           # r

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n (remaining rows)
    movq    %rdx, %r14              # r14 = current row of A
    movq    %rcx, %r15              # r15 = s
    movq    %r8,  %rbx              # rbx = current q output
    movq    %r9,  %rbp              # rbp = p

    andq    $-4, %rdi               # rdi = V = m rounded down to a multiple of 4
    movq    %r12, %rsi
    shlq    $3, %rsi                # rsi = row stride = 8*m

    # Initialize all elements of s to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              # j = 0

.Ls_init_vector:
    cmpq    %rdi, %rax
    jge     .Ls_init_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Ls_init_vector

.Ls_init_scalar:
    cmpq    %r12, %rax
    jge     .Lrow_start
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Ls_init_scalar

    # Process one row of A per iteration.
.Lrow_start:
    vbroadcastsd (%r11), %ymm1      # r[i] in all four lanes
    vxorpd  %ymm2, %ymm2, %ymm2     # vector dot-product accumulator
    xorl    %eax, %eax              # j = 0

.Lrow_vector:
    cmpq    %rdi, %rax
    jge     .Lreduce_q

    vmovupd (%r14,%rax,8), %ymm0    # four A values
    vmovupd (%rbp,%rax,8), %ymm3    # four p values
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate A*p for q[i]

    vmovupd (%r15,%rax,8), %ymm3    # current s values
    vmulpd  %ymm1, %ymm0, %ymm0     # A*r[i]
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector

.Lreduce_q:
    # Reduce the four q accumulator lanes to one scalar double.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lrow_scalar:
    cmpq    %r12, %rax
    jge     .Lrow_done

    vmovsd  (%r14,%rax,8), %xmm0    # A[i,j]
    vmovsd  (%rbp,%rax,8), %xmm3    # p[j]
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     # q[i] += A[i,j]*p[j]

    vmulsd  %xmm1, %xmm0, %xmm0     # A[i,j]*r[i]
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)    # s[j] += A[i,j]*r[i]

    incq    %rax
    jmp     .Lrow_scalar

.Lrow_done:
    vmovsd  %xmm2, (%rbx)           # q[i]

    addq    %rsi, %r14              # next row of A
    addq    $8, %r11                # next r element
    addq    $8, %rbx                # next q element
    decq    %r13
    jnz     .Lrow_start

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
