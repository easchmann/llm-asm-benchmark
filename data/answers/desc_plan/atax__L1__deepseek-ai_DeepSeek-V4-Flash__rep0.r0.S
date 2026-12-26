    .text
    .globl atax
    .type atax, @function

atax:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Save arguments in callee-saved registers
    movq %rdi, %rbx          # m = rbx
    movq %rsi, %r12          # n = r12
    movq %rdx, %r13          # A base (will be updated per row)
    movq %rcx, %r14          # x base
    movq %r8, %r15           # y base
    movq %r9, %rbp           # tmp base

    # Step 1: Initialize y to zero
    xorl %eax, %eax          # counter = 0
.Lzero_y_loop:
    cmpq %rax, %r12          # if counter >= n, done
    jle .Lzero_y_done
    movsd $0.0, (%r15,%rax,8) # y[counter] = 0.0
    incq %rax
    jmp .Lzero_y_loop
.Lzero_y_done:

    # Step 2: Outer loop over rows i = 0 to m-1
    xorl %eax, %eax          # row index i = 0
.Louter_loop:
    cmpq %rax, %rbx          # if i >= m, done
    jge .Louter_done

    # Step 2a: Compute tmp[i] = dot product of row i with x
    # r13 points to A row i (base + i*n*8)
    # We need to compute: A[i*n + j] * x[j] for j = 0..n-1
    # Use vector accumulator in %ymm0 (zero initialized)
    vxorpd %ymm0, %ymm0, %ymm0  # zero accumulator

    # Vector loop: process 4 doubles at a time
    xorl %esi, %esi          # j = 0
    leaq -4(%r12), %rcx      # n-4 for bound check
    cmpq %rcx, %rsi          # if j > n-4, skip vector loop
    jg .Lvec_tail_1

.Lvec_loop_1:
    # Load A[i][j..j+3] and x[j..j+3]
    vmovupd (%r13,%rsi,8), %ymm1     # A[i][j..j+3]
    vmovupd (%r14,%rsi,8), %ymm2     # x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0  # acc += a * x
    addq $4, %rsi
    cmpq %rcx, %rsi
    jle .Lvec_loop_1

.Lvec_tail_1:
    # Handle remaining elements (0-3) with scalar SSE
    cmpq %r12, %rsi
    jge .Ltail_done_1
    movsd (%r13,%rsi,8), %xmm1
    movsd (%r14,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rsi
    jmp .Lvec_tail_1
.Ltail_done_1:

    # Store tmp[i]
    vmovsd %xmm0, (%rbp,%rax,8)      # tmp[i] = accumulator

    # Step 2b: Update y[j] += A[i][j] * tmp[i]
    # Broadcast tmp[i] to all lanes
    vbroadcastsd (%rbp,%rax,8), %ymm3 # %ymm3 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    # Vector loop: process 4 elements at a time
    xorl %esi, %esi          # j = 0
    leaq -4(%r12), %rcx      # n-4
    cmpq %rcx, %rsi
    jg .Lvec_tail_2

.Lvec_loop_2:
    # Load current y[j..j+3]
    vmovupd (%r15,%rsi,8), %ymm4     # y[j..j+3]
    # Load A[i][j..j+3]
    vmovupd (%r13,%rsi,8), %ymm1     # A[i][j..j+3]
    # Multiply by tmp[i] broadcast
    vmulpd %ymm1, %ymm3, %ymm5       # a * tmp[i]
    # Add to y
    vaddpd %ymm5, %ymm4, %ymm4      # y += a * tmp[i]
    # Store back
    vmovupd %ymm4, (%r15,%rsi,8)
    addq $4, %rsi
    cmpq %rcx, %rsi
    jle .Lvec_loop_2

.Lvec_tail_2:
    # Scalar tail
    cmpq %r12, %rsi
    jge .Ltail_done_2
    movsd (%r13,%rsi,8), %xmm1       # a = A[i][j]
    mulsd %xmm3, %xmm1               # a * tmp[i]
    movsd (%r15,%rsi,8), %xmm2       # y[j]
    addsd %xmm1, %xmm2               # y[j] + a*tmp[i]
    movsd %xmm2, (%r15,%rsi,8)       # store back
    incq %rsi
    jmp .Lvec_tail_2
.Ltail_done_2:

    # Advance pointers for next row
    # r13 += n*8 (row stride)
    movq %r12, %rcx
    shlq $3, %rcx                    # n*8
    addq %rcx, %r13

    # Increment row index
    incq %rax
    jmp .Louter_loop

.Louter_done:

    # Epilogue: restore callee-saved registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size atax, .-atax
