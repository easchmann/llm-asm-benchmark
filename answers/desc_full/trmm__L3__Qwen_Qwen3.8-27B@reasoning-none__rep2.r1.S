# x86-64 Linux, System V ABI
# void trmm(long m, long n, double alpha, const double *A, double *B)
# A: m x m unit lower triangular, row-major.
# B: m x n, row-major.
# Compute B := alpha * A^T * B.
# A is unit lower triangular: diagonal = 1, entries below diagonal used.
# A^T is unit upper triangular: (A^T)[i][j] = A[j][i] for j >= i.
# So (A^T * B)[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j].

    .text
    .globl trmm
    .type trmm, @function

trmm:
    # On entry (System V ABI):
    #   %rdi = m
    #   %rsi = n
    #   %rdx = alpha (in xmm0? No, wait: double alpha is passed in xmm0)
    #   %rcx = A
    #   %r8  = B
    
    # Wait, let me re-check the calling convention for doubles.
    # System V ABI:
    # rdi, rsi, rdx, rcx, r8, r9, r10, r11 are integer/pointer args.
    # xmm0-xmm7 are floating point args.
    # 
    # Prototype: void trmm(long m, long n, double alpha, const double *A, double *B)
    # Arg 1: long m -> rdi
    # Arg 2: long n -> rsi
    # Arg 3: double alpha -> xmm0
    # Arg 4: const double *A -> rdx
    # Arg 5: double *B -> rcx
    
    # Let's verify this order.
    # 1. m (long) -> rdi
    # 2. n (long) -> rsi
    # 3. alpha (double) -> xmm0
    # 4. A (ptr) -> rdx
    # 5. B (ptr) -> rcx
    
    # The previous code assumed:
    # rcx = m, rdx = n, xmm0 = alpha, rsi = A, rdi = B
    # This was WRONG. That explains the register clobber and wrong results.

    # Save callee-saved registers
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save xmm0 (alpha) to a memory location we can access later
    # We need to be careful with the stack alignment and offsets.
    # Let's just store it on the stack.
    
    # Save alpha
    # We will use r15 to hold alpha? No, r15 is integer.
    # Let's store alpha in a stack slot.
    # Current stack:
    # [rsp+0] : rbp
    # [rsp+8] : rbx
    # [rsp+16]: r12
    # [rsp+24]: r13
    # [rsp+32]: r14
    # [rsp+40]: r15
    # We can store alpha at [rsp] before pushing more, or after.
    # Let's just use a dedicated spot.
    
    # Let's map the arguments to our working registers:
    mov  %rdi, %r12      # r12 = m
    mov  %rsi, %r13      # r13 = n
    mov  %rdx, %r14      # r14 = A
    mov  %rcx, %r15      # r15 = B
    
    # alpha is in xmm0. We need to save it because we will clobber xmm registers.
    # We'll store it in a local variable on the stack.
    # Let's create space for it.
    sub  $16, %rsp       # 16 bytes for alpha (double)
    movsd %xmm0, (%rsp)  # Store alpha at [rsp]

    # Loop variables:
    # i: 0 to m-1
    # j: 0 to n-1
    # k: i to m-1
    
    # We will iterate i from 0 to m-1
    mov  $0, %rax         # rax = i

.Loop_i:
    cmp  %rax, %r12       # compare i with m
    jge  .Done_i          # if i >= m, done

    # For this i, iterate j from 0 to n-1
    mov  $0, %rbx         # rbx = j

.Loop_j:
    cmp  %rbx, %r13       # compare j with n
    jge  .Next_i          # if j >= n, next i

    # Initialize accumulator for B[i][j]
    xorpd %xmm1, %xmm1    # xmm1 = 0.0

    # Inner loop k from i to m-1
    mov  %rax, %rcx       # rcx = k = i

.Loop_k:
    cmp  %rcx, %r12       # compare k with m
    jge  .Compute_result  # if k >= m, done with inner loop

    # Compute A[k][i]
    # Index in A: k * m + i
    # r12 = m, rax = i, rcx = k
    mov  %rcx, %r8
    imul %r12, %r8        # r8 = k * m
    add  %rax, %r8        # r8 = k * m + i
    lea  (%r14, %r8, 8), %r9   # r9 = address of A[k][i]
    movsd (%r9), %xmm2    # xmm2 = A[k][i]

    # Compute B[k][j]
    # Index in B: k * n + j
    # r13 = n, rbx = j, rcx = k
    mov  %rcx, %r10
    imul %r13, %r10       # r10 = k * n
    add  %rbx, %r10       # r10 = k * n + j
    lea  (%r15, %r10, 8), %r11   # r11 = address of B[k][j]
    movsd (%r11), %xmm3   # xmm3 = B[k][j]

    # Accumulate: acc += A[k][i] * B[k][j]
    mulsd %xmm2, %xmm3    # xmm3 = A[k][i] * B[k][j]
    addsd %xmm3, %xmm1    # xmm1 += xmm3

    # k++
    add  $1, %rcx
    jmp  .Loop_k

.Compute_result:
    # Result = alpha * acc
    # Load alpha
    movsd (%rsp), %xmm4   # xmm4 = alpha
    mulsd %xmm1, %xmm4    # xmm4 = alpha * acc

    # Store to B[i][j]
    # Index in B: i * n + j
    mov  %rax, %r8
    imul %r13, %r8        # r8 = i * n
    add  %rbx, %r8        # r8 = i * n + j
    lea  (%r15, %r8, 8), %r9   # r9 = address of B[i][j]
    movsd %xmm4, (%r9)    # B[i][j] = result

    # j++
    add  $1, %rbx
    jmp  .Loop_j

.Next_i:
    # i++
    add  $1, %rax
    jmp  .Loop_i

.Done_i:
    # Restore stack and registers
    add  $16, %rsp        # pop alpha space
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
