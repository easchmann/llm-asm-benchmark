    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    # Save parameters
    movq  %rdi, %r15        # tsteps
    movq  %rsi, %r14        # n
    movq  %rdx, %r13        # A
    movq  %rcx, %r12        # B

    # Load constant 0.2 into xmm7
    movsd .Ltwentieth(%rip), %xmm7

.Ltstep_loop:
    testq %r15, %r15
    jz    .Ldone

    # B update from A
    movq  $1, %r8           # i = 1

.LB_outer:
    movq  %r14, %rax
    subq  $1, %rax          # n-1
    cmpq  %rax, %r8
    jge   .LB_done

    # compute row pointers for A: up, cur, down
    movq  %r8, %rax
    subq  $1, %rax
    imulq %r14, %rax
    leaq  (%r13,%rax,8), %r11   # ptrA_up

    movq  %r8, %rax
    imulq %r14, %rax
    leaq  (%r13,%rax,8), %rbx   # ptrA_cur

    movq  %r8, %rax
    addq  $1, %rax
    imulq %r14, %rax
    leaq  (%r13,%rax,8), %rsi   # ptrA_down

    # pointer to B current row
    movq  %r8, %rax
    imulq %r14, %rax
    leaq  (%r12,%rax,8), %rdi   # ptrB_cur

    # inner column loop: j = 1 to n-2
    movq  $1, %rdx

.LB_inner:
    movq  %r14, %rax
    subq  $1, %rax
    cmpq  %rax, %rdx
    jge   .LB_row_done

    # load neighbors
    movsd  -8(%rbx,%rdx,8), %xmm0   # A[i][j-1]
    movsd  0(%rbx,%rdx,8), %xmm1    # A[i][j]
    movsd  8(%rbx,%rdx,8), %xmm2    # A[i][j+1]
    movsd  0(%r11,%rdx,8), %xmm3    # A[i-1][j]
    movsd  0(%rsi,%rdx,8), %xmm4    # A[i+1][j]

    # sum all five
    addsd  %xmm0, %xmm1
    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    addsd  %xmm4, %xmm1

    # multiply by 0.2
    mulsd  %xmm7, %xmm1

    # store to B[i][j]
    movsd  %xmm1, (%rdi,%rdx,8)

    incq   %rdx
    jmp    .LB_inner

.LB_row_done:
    incq   %r8
    jmp    .LB_outer

.LB_done:

    # A update from B
    movq  $1, %r8           # i = 1

.LA_outer:
    movq  %r14, %rax
    subq  $1, %rax
    cmpq  %rax, %r8
    jge   .LA_done

    # compute row pointers for B: up, cur, down
    movq  %r8, %rax
    subq  $1, %rax
    imulq %r14, %rax
    leaq  (%r12,%rax,8), %r11   # ptrB_up

    movq  %r8, %rax
    imulq %r14, %rax
    leaq  (%r12,%rax,8), %rbx   # ptrB_cur

    movq  %r8, %rax
    addq  $1, %rax
    imulq %r14, %rax
    leaq  (%r12,%rax,8), %rsi   # ptrB_down

    # pointer to A current row
    movq  %r8, %rax
    imulq %r14, %rax
    leaq  (%r13,%rax,8), %rdi   # ptrA_cur

    # inner column loop: j = 1 to n-2
    movq  $1, %rdx

.LA_inner:
    movq  %r14, %rax
    subq  $1, %rax
    cmpq  %rax, %rdx
    jge   .LA_row_done

    # load neighbors
    movsd  -8(%rbx,%rdx,8), %xmm0   # B[i][j-1]
    movsd  0(%rbx,%rdx,8), %xmm1    # B[i][j]
    movsd  8(%rbx,%rdx,8), %xmm2    # B[i][j+1]
    movsd  0(%r11,%rdx,8), %xmm3    # B[i-1][j]
    movsd  0(%rsi,%rdx,8), %xmm4    # B[i+1][j]

    # sum all five
    addsd  %xmm0, %xmm1
    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    addsd  %xmm4, %xmm1

    # multiply by 0.2
    mulsd  %xmm7, %xmm1

    # store to A[i][j]
    movsd  %xmm1, (%rdi,%rdx,8)

    incq   %rdx
    jmp    .LA_inner

.LA_row_done:
    incq   %r8
    jmp    .LA_outer

.LA_done:

    decq   %r15
    jmp    .Ltstep_loop

.Ldone:
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

.Lend:
    .size jacobi2d, .Lend - jacobi2d

    .section .rodata
.Ltwentieth:
    .double 0.2
