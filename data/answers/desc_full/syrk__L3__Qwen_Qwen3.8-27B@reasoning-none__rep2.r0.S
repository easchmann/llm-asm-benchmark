    .text
    .globl syrk
    .type syrk, @function

syrk:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # System V x86-64:
    #   %rdi = n
    #   %rsi = m
    #   %rdx = alpha (double, in xmm0? No, integers/pointers in registers, doubles in xmm regs)
    #   Actually: double alpha is in %xmm0, double beta in %xmm1
    #   %rcx = C (double*)
    #   %r8  = A (const double*)
    #   %r9  = (unused or additional arg)

    # Wait, let me re-check the System V calling convention for x86-64 Linux:
    # Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
    # Floating-point args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
    # 
    # The function signature is:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    #
    # So:
    #   n    -> %rdi
    #   m    -> %rsi
    #   alpha -> %xmm0
    #   beta  -> %xmm1
    #   C     -> %rdx
    #   A     -> %rcx
    #
    # Wait, that's not right either. Let me count again.
    # Integer/pointer arguments are passed in: rdi, rsi, rdx, rcx, r8, r9
    # Floating point arguments are passed in: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
    #
    # The order of arguments in the function call:
    # 1. n (long) - integer -> rdi
    # 2. m (long) - integer -> rsi
    # 3. alpha (double) - FP -> xmm0
    # 4. beta (double) - FP -> xmm1
    # 5. C (double*) - pointer -> rdx
    # 6. A (const double*) - pointer -> rcx
    #
    # So: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    sub $0x20, %rsp

    # Load alpha and beta into registers for repeated use
    # alpha is in xmm0, beta is in xmm1
    # We need to be careful with these - they're consumed in the computation

    # %rdi = n, %rsi = m
    # %rdx = C, %rcx = A
    # %xmm0 = alpha, %xmm1 = beta

    # We need to compute for each (i, j) with j <= i:
    # C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
    #
    # A is n x m, row-major. A[i][k] is at A + i*m + k
    # C is n x n, row-major. C[i][j] is at C + i*n + j

    # Let's set up:
    # r12 = n
    # r13 = m  
    # r14 = C
    # r15 = A
    # rbx = pointer helpers

    mov %rdi, %r12   # r12 = n
    mov %rsi, %r13   # r13 = m
    mov %rdx, %r14   # r14 = C
    mov %rcx, %r15   # r15 = A

    # If n == 0, nothing to do (but problem says n >= 1)
    test %r12, %r12
    jle .syrk_done

    # Outer loop: i = 0 to n-1
    # For each i, compute the dot product of row i of A with each row j (j <= i) of A
    # Then update C[i][j] = beta * C[i][j] + alpha * dot

    # Let's store alpha and beta in saved XMM registers
    # We'll use xmm0 for alpha, xmm1 for beta (they're already there)
    # But we need to preserve them across iterations. Let me save them.

    # Actually, xmm0 and xmm1 are caller-saved. The caller expects them to be 
    # whatever they were after the call (since they're caller-saved, the caller 
    # shouldn't rely on them). But we can use them freely.
    # However, I need to be careful not to clobber them if I want to reuse alpha/beta.
    # Let me copy them to other XMM registers.

    # We'll use:
    # xmm2 = alpha (copy)
    # xmm3 = beta (copy)

    movsd %xmm0, %xmm2  # xmm2 = alpha
    movsd %xmm1, %xmm3  # xmm3 = beta

    # Now i loop
    mov $0, %rbx         # i = 0

.syrk_i_loop:
    cmp %rbx, %r12
    jge .syrk_done

    # r12 = n, rbx = i
    # Row i of A starts at A + i * m
    # C row i starts at C + i * n

    # Compute pointer to A row i
    # a_row_i = A + i * m
    mov %rbx, %rax
    imul %r13, %rax      # rax = i * m
    add %r15, %rax       # rax = A + i*m  (pointer to A[i][0])
    mov %rax, %r11       # r11 = pointer to A row i

    # Compute pointer to C row i
    # c_row_i = C + i * n
    mov %rbx, %rax
    imul %r12, %rax      # rax = i * n
    add %r14, %rax       # rax = C + i*n  (pointer to C[i][0])
    mov %rax, %r10       # Wait, I didn't save r10. Let me use a different register.
    
    # Actually, let me redo register usage:
    # r11 = A row i pointer
    # Let me use rbx for i (already)
    # rax for temp
    
    # c_row_i pointer: let me keep it in rax temporarily, then move to a saved reg
    # I'll use r10... but r10 is caller-saved (r10, r11, r8, r9 are caller-saved in System V)
    # Actually r10-r15: r10, r11 are caller-saved, r12-r15 are callee-saved
    # I've saved r12-r15. r10 and r11 are caller-saved, so I can use them freely.

    mov %rbx, %rax
    imul %r12, %rax      # rax = i * n
    add %r14, %rax       # rax = C + i*n
    mov %rax, %r10       # r10 = C row i pointer

    # Now inner loop: j = 0 to i
    # For each j, compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # Then C[i][j] = beta * C[i][j] + alpha * dot

    mov $0, %rax         # j = 0

.syrk_j_loop:
    cmp %rbx, %rax       # j <= i? (rax = j, rbx = i)
    jg .syrk_next_i

    # rax = j
    # Compute pointer to A row j
    # a_row_j = A + j * m
    mov %rax, %r9
    imul %r13, %r9       # r9 = j * m
    add %r15, %r9        # r9 = A + j*m (pointer to A[j][0])

    # Now compute dot product of r11 (A row i) and r9 (A row j), length m (r13)
    # dot = 0
    # for k = 0 to m-1: dot += A_row_i[k] * A_row_j[k]

    # Use SSE to process 2 doubles at a time
    # Initialize accumulator in xmm0 (we'll overwrite, but we saved alpha/beta in xmm2/xmm3)
    xorpd %xmm0, %xmm0   # dot = 0

    mov %r11, %rsi       # rs_i = A row i pointer (source 1)
    mov %r9, %rdi        # rd_i = A row j pointer (source 2)
    mov %r13, %rcx       # rcx = m (length in doubles)

    # We need to handle m not necessarily even. Let's do a loop.
    # Process 2 doubles at a time if possible.

    # Align? Let's just do it simply.
    # Number of pairs = m / 2, remainder = m % 2

    # Let's do: while m >= 2, process 2 at a time
    # Then if m is odd, process 1 more.

    # Actually, let's just do a simple loop processing 2 at a time, handling the odd case.
    
    # Save m
    # We'll use r8 for the remaining count... wait, r8 is caller-saved, I can use it.
    # Let me use r11... no, r11 is the A row i pointer. 
    # Let me use r8 for the loop counter.

    mov %r13, %r8        # r8 = m (number of elements to process)

.syrk_dot_loop:
    test %r8, %r8
    je .syrk_dot_done

    # Load 2 doubles from rs_i and rd_i if r8 >= 2
    cmp $2, %r8
    jl .syrk_dot_odd

    # Load 2 doubles
    movsd (%rsi), %xmm1       # temp for A[i][k]
    movsd 8(%rsi), %xmm4      # temp for A[i][k+1]
    movsd (%rdi), %xmm5       # temp for A[j][k]
    movsd 8(%rdi), %xmm6      # temp for A[j][k+1]
    
    # Multiply and accumulate
    mulsd %xmm5, %xmm1         # xmm1 = A[i][k] * A[j][k]
    mulsd %xmm6, %xmm4         # xmm4 = A[i][k+1] * A[j][k+1]
    
    addsd %xmm1, %xmm0         # dot += A[i][k] * A[j][k]
    addsd %xmm4, %xmm0         # dot += A[i][k+1] * A[j][k+1]
    
    add $16, %rsi              # advance by 2 doubles
    add $16, %rdi
    sub $2, %r8
    jmp .syrk_dot_loop

.syrk_dot_odd:
    # Process one more
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    # We're done with dot product
    jmp .syrk_dot_done

.syrk_dot_done:
    # xmm0 = dot product
    # Now compute: C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at r10 + j * n
    
    # Load C[i][j]
    mov %rax, %r9              # r9 = j
    imul %r12, %r9             # r9 = j * n
    add %r14, %r9              # r9 = C + j*n  -- WAIT, this is C[j*n], not C[i*n + j]
    
    # Oops! C[i][j] = C[i*n + j], not C[j*n + i].
    # C row i starts at C + i*n, and element j is at offset j.
    # So C[i][j] is at C + i*n + j = r10 + j
    # Since r10 already points to C + i*n, C[i][j] is at r10 + j*8 (each double is 8 bytes)
    
    # r10 = pointer to C[i][0]
    # C[i][j] is at r10 + j * 8
    # j is in %rax
    # So offset = j * 8
    # Use lea or mul
    
    mov %rax, %r9
    sal $3, %r9                # r9 = j * 8
    add %r10, %r9              # r9 = &C[i][j]
    
    # Load C[i][j]
    movsd (%r9), %xmm1
    # Multiply by beta
    mulsd %xmm3, %xmm1         # xmm1 = beta * C[i][j]
    # Multiply dot by alpha
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4         # xmm4 = alpha * dot
    # Add
    addsd %xmm4, %xmm1         # xmm1 = beta*C[i][j] + alpha*dot
    # Store back
    movsd %xmm1, (%r9)

    # Next j
    inc %rax
    jmp .syrk_j_loop

.syrk_next_i:
    # Next i
    inc %rbx
    jmp .syrk_i_loop

.syrk_done:
    add $0x20, %rsp
    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size syrk, .-syrk
