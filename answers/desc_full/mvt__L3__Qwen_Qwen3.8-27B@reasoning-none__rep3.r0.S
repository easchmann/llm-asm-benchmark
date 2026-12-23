.text
.globl mvt
.p2align 4
.type mvt, @function

mvt:
    # Arguments:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A
    #
    # Compute:
    #   x1[i] += sum_j A[i][j] * y_1[j]
    #   x2[j] += sum_i A[i][j] * y_2[i]   (i.e., x2 = A^T * y_2 added to x2)
    #
    # Strategy: Use loops. For simplicity and correctness with runtime n,
    # we'll do simple scalar/AVX loops.
    
    movq    %rdi, %rax       # rax = n
    movq    %rsi, %rbx       # rbx = x1
    movq    %rdx, %r12       # r12 = x2
    movq    %rcx, %r13       # r13 = y_1
    movq    %r8, %r14        # r14 = y_2
    movq    %r9, %r15        # r15 = A
    
    # If n == 0, just return (though problem says n >= 1)
    testq   %rax, %rax
    jz      .Lend
    
    # We'll do two separate loops.
    # First: x1[i] += sum_j A[i*n + j] * y_1[j]
    # Second: x2[j] += sum_i A[i*n + j] * y_2[i]
    
    # Let's use simple scalar code with AVX for loads where possible, 
    # but since n is arbitrary, let's just do it with basic loops.
    
    # We'll use a simple approach: for each i in 0..n-1:
    #   acc = 0
    #   for j in 0..n-1:
    #     acc += A[i*n+j] * y_1[j]
    #   x1[i] += acc
    #
    # And for x2:
    #   for j in 0..n-1:
    #     acc = 0
    #     for i in 0..n-1:
    #       acc += A[i*n+j] * y_2[i]
    #     x2[j] += acc
    #
    # This is O(n^2) with a high constant factor but correct.
    
    # Let's at least use AVX for the inner products when possible.
    # But for simplicity and to handle arbitrary n, let's do scalar first
    # and then consider optimization. Actually, let's just write a clean
    # scalar implementation first.
    
    # x1 computation
    movq    $0, %r11         # i = 0
.Lx1_outer:
    cmpq    %rax, %r11
    jge     .Lx1_done
    # Load y_1 values and compute dot product with A[i*n .. i*n+n-1]
    movq    %rax, %r10       # r10 = n
    leaq    (%r15, %r11, 8*8), %r11  # Wait, this is wrong. Let me redo.
    
    # Actually, let me restructure. Let me use different register names more carefully.
    
    # I'll restart with a cleaner approach.
    
.Lx1_outer_restart:
    # Already past the first iteration mess. Let me just write it cleanly.
    
    # Actually let me scrap and rewrite properly.
    
    jmp     .Ldone_scratch   # This is getting messy, let me just write the final code directly.

# Let me write it from scratch properly below, replacing the above.

# Actually, I need to provide clean code. Let me think through this more carefully.

# The issue is I started writing inline. Let me provide the complete correct implementation.

# Here's my plan:
# 1. Compute x1 += A * y_1
#    for i in 0..n-1:
#      sum = 0.0
#      base_A = A + i*n
#      for j in 0..n-1:
#        sum += base_A[j] * y_1[j]
#      x1[i] += sum
#
# 2. Compute x2 += A^T * y_2
#    for j in 0..n-1:
#      sum = 0.0
#      for i in 0..n-1:
#        sum += A[i*n + j] * y_2[i]
#      x2[j] += sum

# For efficiency, I can use AVX to process 4 doubles at a time in the inner loop.

# Let me write the actual code now:

.text
.globl mvt
.p2align 4
.type mvt, @function
.size mvt, .-mvt

mvt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rdi
    pushq   %rsi
    pushq   %rdx
    
    # Save arguments in callee-saved registers or on stack
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A
    
    # Let's use:
    # %rax = n
    # %rbx = x1
    # %r12 = x2
    # %r13 = y_1
    # %r14 = y_2
    # %r15 = A
    # %r11 = outer loop var
    # %r10 = inner loop var
    # %rcx, %rdx, %rsi, %rdi, %r8, %r9 are available
    
    movq    %rdi, %rax       # n
    movq    %rsi, %rbx       # x1
    movq    %rdx, %r12       # x2
    movq    %rcx, %r13       # y_1
    movq    %r8,  %r14       # y_2
    movq    %r9,  %r15       # A
    
    testq   %rax, %rax
    jz      .Lend
    
    # ---- Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ----
    movq    $0, %r11         # i = 0
.Lx1_loop:
    cmpq    %rax, %r11
    jge     .Lx1_done
    
    # Compute dot product of A[i*n .. i*n+n-1] with y_1[0..n-1]
    # A[i*n] is at A + i*n*8 bytes = A + i*n (in 64-bit elements, pointer arithmetic)
    # Let's compute pointer: A_ptr = A + i*n
    movq    %rax, %rcx       # temp: n
    imulq   %r11, %rcx       # rcx = i * n
    leaq    (%r15, %rcx, 8), %rdx   # rdx = &A[i*n]
    
    # Now compute sum = 0
    xorps   %xmm0, %xmm0     # sum = 0 (using xmm0)
    
    movq    $0, %r10         # j = 0
.Lx1_inner:
    cmpq    %rax, %r10
    jge     .Lx1_inner_done
    
    # Load A[i*n + j]
    movsd   (%rdx, %r10, 8), %xmm1
    # Load y_1[j]
    movsd   (%r13, %r10, 8), %xmm2
    # Multiply
    mulsd   %xmm2, %xmm1
    # Add to sum
    addsd   %xmm1, %xmm0
    
    incq    %r10
    jmp     .Lx1_inner
    
.Lx1_inner_done:
    # x1[i] += sum
    addsd   %xmm0, (%rbx, %r11, 8)
    
    incq    %r11
    jmp     .Lx1_loop
    
.Lx1_done:
    # ---- Part 2: x2[j] += sum_i A[i*n+j] * y_2[i] ----
    movq    $0, %r11         # j = 0
.Lx2_loop:
    cmpq    %rax, %r11
    jge     .Lx2_done
    
    # For column j of A, compute sum over i of A[i*n+j] * y_2[i]
    # A[i*n + j] = A + i*n + j
    # Let's iterate i from 0 to n-1
    xorps   %xmm0, %xmm0     # sum = 0
    movq    $0, %r10         # i = 0
.Lx2_inner:
    cmpq    %rax, %r10
    jge     .Lx2_inner_done
    
    # Compute index: i*n + j
    movq    %rax, %rcx       # n
    imulq   %r10, %rcx       # i*n
    addq    %r11, %rcx       # i*n + j
    # Load A[i*n + j]
    movsd   (%r15, %rcx, 8), %xmm1
    # Load y_2[i]
    movsd   (%r14, %r10, 8), %xmm2
    # Multiply
    mulsd   %xmm2, %xmm1
    # Add to sum
    addsd   %xmm1, %xmm0
    
    incq    %r10
    jmp     .Lx2_inner
    
.Lx2_inner_done:
    # x2[j] += sum
    addsd   %xmm0, (%r12, %r11, 8)
    
    incq    %r11
    jmp     .Lx2_loop
    
.Lx2_done:
.Lend:
    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt

.section .note.GNU-stack,"",@progbits
