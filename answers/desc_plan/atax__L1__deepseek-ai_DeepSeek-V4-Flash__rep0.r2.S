    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Save arguments in callee-saved
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A base
    movq %rcx, %r14          # x base
    movq %r8, %r15           # y base
    movq %r9, %rbp           # tmp base

    # Zero y[0..n-1]
    xorl %eax, %eax
    xorpd %xmm0, %xmm0
.Lzero_y:
    cmpq %rax, %r12
    jle .Lzero_y_done
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    jmp .Lzero_y
.Lzero_y_done:

    # Outer loop over rows i = 0..m-1
    xorl %eax, %eax          # i = 0
.Louter:
    cmpq %rbx, %rax
    jge .Louter_done

    # r13 points to current row (updated at end)
    # Compute tmp[i] = sum_j A[i][j]*x[j]
    xorpd %xmm0, %xmm0       # accumulator
    xorl %esi, %esi          # j = 0

    # Main loop: process 2 doubles at a time using SSE2
    movq %r12, %rcx
    shrq $1, %rcx            # n/2 count for pairs
    testq %rcx, %rcx
    jz .Lscalar_tail1

.Lpair_loop:
    movupd (%r13,%rsi,8), %xmm1   # A[i][j], A[i][j+1]
    movupd (%r14,%rsi,8), %xmm2   # x[j], x[j+1]
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $2, %rsi
    decq %rcx
    jnz .Lpair_loop

.Lscalar_tail1:
    # Handle remaining 1 element if n is odd
    cmpq %r12, %rsi
    jge .Ldot_done
    movsd (%r13,%rsi,8), %xmm1
    movsd (%r14,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rsi

.Ldot_done:
    # Store tmp[i]
    movsd %xmm0, (%rbp,%rax,8)

    # Update y[j] += A[i][j] * tmp[i]
    # Broadcast tmp[i] to both lanes of xmm3
    movsd (%rbp,%rax,8), %xmm3
    movlhps %xmm3, %xmm3     # broadcast to upper lane

    xorl %esi, %esi
    movq %r12, %rcx
    shrq $1, %rcx
    testq %rcx, %rcx
    jz .Lscalar_tail2

.Lpair_loop2:
    movupd (%r13,%rsi,8), %xmm1    # A[i][j], A[i][j+1]
    movupd (%r15,%rsi,8), %xmm2    # y[j], y[j+1]
    mulpd %xmm3, %xmm1
    addpd %xmm1, %xmm2
    movupd %xmm2, (%r15,%rsi,8)
    addq $2, %rsi
    decq %rcx
    jnz .Lpair_loop2

.Lscalar_tail2:
    cmpq %r12, %rsi
    jge .Lupdate_done
    movsd (%r13,%rsi,8), %xmm1
    mulsd %xmm3, %xmm1
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r15,%rsi,8)
    incq %rsi

.Lupdate_done:
    # Advance A pointer to next row
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %r13

    incq %rax
    jmp .Louter

.Louter_done:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size atax, .-atax
