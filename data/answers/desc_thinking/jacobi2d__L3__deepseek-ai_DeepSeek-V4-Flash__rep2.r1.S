    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# The function computes tsteps iterations of:
#   B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
#   A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])
# for interior elements 1 <= i, j <= n-2
# border elements remain unchanged

jacobi2d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          # alignment

    # Save parameters
    movq  %rdi, %r15        # tsteps
    movq  %rsi, %r14        # n
    movq  %rdx, %r13        # A
    movq  %rcx, %r12        # B

    # Load constant 0.2 into xmm7 for scalar operations
    movsd .Ltwentieth(%rip), %xmm7

.Ltstep_loop:
    testq %r15, %r15
    jz    .Ldone

    # --- B update from A ---
    # For row i = 1 .. n-2
    # For col j = 1 .. n-2
    movq  $1, %r8           # i = 1

.LB_outer:
    # if i >= n-1 -> stop (interior rows are 1..n-2)
    movq  %r14, %rax
    subq  $1, %rax          # n-1
    cmpq  %rax, %r8
    jge   .LB_done

    # compute row pointers for A: up, cur, down
    movq  %r8, %rax
    subq  $1, %rax          # i-1
    imulq %r14, %rax
    leaq  (%r13,%rax,8), %r11   # ptrA_up = A + (i-1)*n

    movq  %r8, %rax
    imulq %r14, %rax
    leaq  (%r13,%rax,8), %rbx   # ptrA_cur = A + i*n

    movq  %r8, %rax
    addq  $1, %rax          # i+1
    imulq %r14, %rax
    leaq  (%r13,%rax,8), %rsi   # ptrA_down = A + (i+1)*n

    # pointer to B current row
    movq  %r8, %rax
    imulq %r14, %rax
    leaq  (%r12,%rax,8), %rdi   # ptrB_cur = B + i*n

    # inner column loop: j = 1 .. n-2
    movq  $1, %rdx

.LB_inner:
    # if j >= n-1 -> done with this row
    movq  %r14, %rax
    subq  $1, %rax          # n-1
    cmpq  %rax, %rdx
    jge   .LB_row_done

    # load neighbors
    movsd  -8(%rbx,%rdx,8), %xmm0   # A[i][j-1] (left)
    movsd  0(%rbx,%rdx,8), %xmm1    # A[i][j]   (center)
    movsd  8(%rbx,%rdx,8), %xmm2    # A[i][j+1] (right)
    movsd  0(%r11,%rdx,8), %xmm3    # A[i-1][j] (up)
    movsd  0(%rsi,%rdx,8), %xmm4    # A[i+1][j] (down)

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

    # --- A update from B ---
    # For row i = 1 .. n-2
    movq  $1, %r8           # i = 1

.LA_outer:
    # if i >= n-1 -> done
    movq  %r14, %rax
    subq  $1, %rax
    cmpq  %rax, %r8
    jge   .LA_done

    # compute row pointers for B: up, cur, down
    movq  %r8, %rax
    subq  $1, %rax          # i-1
    imulq %r14, %rax
    leaq  (%r12,%rax,8), %r11   # ptrB_up = B + (i-1)*n

    movq  %r8, %rax
    imulq %r14, %rax
    leaq  (%r12,%rax,8), %rbx   # ptrB_cur = B + i*n

    movq  %r8, %rax
    addq  $1, %rax          # i+1
    imulq %r14, %rax
    leaq  (%r12,%rax,8), %rsi   # ptrB_down = B + (i+1)*n

    # pointer to A current row
    movq  %r8, %rax
    imulq %r14, %rax
    leaq  (%r13,%rax,8), %rdi   # ptrA_cur = A + i*n

    # inner column loop: j = 1 .. n-2
    movq  $1, %rdx

.LA_inner:
    # if j >= n-1 -> done with this row
    movq  %r14, %rax
    subq  $1, %rax
    cmpq  %rax, %rdx
    jge   .LA_row_done

    # load neighbors
    movsd  -8(%rbx,%rdx,8), %xmm0   # B[i][j-1] (left)
    movsd  0(%rbx,%rdx,8), %xmm1    # B[i][j]   (center)
    movsd  8(%rbx,%rdx,8), %xmm2    # B[i][j+1] (right)
    movsd  0(%r11,%rdx,8), %xmm3    # B[i-1][j] (up)
    movsd  0(%rsi,%rdx,8), %xmm4    # B[i+1][j] (down)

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

    .section .rodata
.Ltwentieth:
    .double 0.2
    .size jacobi2d, .-jacobi2d
