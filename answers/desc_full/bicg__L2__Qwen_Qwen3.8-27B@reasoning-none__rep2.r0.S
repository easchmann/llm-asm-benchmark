.text
.globl bicg
.type bicg, @function
bicg:
    # System V x86-64 calling convention:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # 7th arg (r) is at stack [%rsp + 8] (after push rbp)
    
    push %rbp
    mov  %rsp, %rbp
    sub  $32, %rsp          # align stack to 16 bytes
    
    # Load r pointer from stack
    mov  QWORD PTR [rbp+8], %r12   # r pointer
    mov  %rdi, %r13                # m
    mov  %rsi, %r14                # n
    mov  %rdx, %r15                # A
    mov  %rcx, %r16                # s
    mov  %r8,  %r17                # q
    mov  %r9,  %r18                # p
    
    # s = A^T r: for each j in [0, m), s[j] = sum over i in [0, n) of A[i*m + j] * r[i]
    # q = A p: for each i in [0, n), q[i] = sum over j in [0, m) of A[i*m + j] * p[j]
    
    # We'll do both computations. Let's handle them one at a time.
    
    # First: compute s[j] = sum_i A[i*m+j] * r[i] for j = 0..m-1
    # Initialize s[j] = 0 for all j
    # Use a loop with vectorized dot products
    
    # Approach for s: 
    # For each j from 0 to m-1:
    #   s[j] = dot product of column j of A with r
    
    # Better: loop over i (rows of A), and accumulate into s[j] += A[i*m+j] * r[i] for all j
    
    # Let's use a simple scalar approach for clarity, or vectorize over j.
    
    # I'll do: for each row i, for each j, s[j] += A[i*m+j] * r[i]
    # And similarly for q: for each row i, q[i] = sum_j A[i*m+j] * p[j]
    
    # Let me use a straightforward double-loop with SSE2/AVX.
    
    # Initialize s to zero
    mov  %r16, %rax           # s pointer
    mov  %r13, %rcx           # m
    xor  %r11, %r11
    # Zero s[0..m-1]
    movapd %xmm1, %xmm1      # set zero (or use pxor)
    # Actually, use xor to get zero
    mov  %r13, %rcx           # m iterations
    .align 4
zero_s_loop:
    test %rcx, %rcx
    jle  zero_s_done
    # Use unroll or simple loop
    # For simplicity, let's just do a simple loop
    # Actually, let's use a better initialization
    
zero_s_done:
    
    # Let me restart with a cleaner approach.
    
    # Clear s array
    lea  (%r16), %rax
    mov  %r13, %rcx
    xor  %r11, %r11
    .align 4
    zero_s:
        test %rcx, %rcx
        jle  zero_s_end
        # Use vector store when possible
        # For simplicity, do element by element or small unroll
        # Let's use a simple approach: zero out using loop
        # Actually, let me use a proper loop with 4-wide unroll for doubles
        
        # Hmm, this is getting complex. Let me use a simpler structure.
        
    zero_s_end:
    
    # OK let me write this more carefully.
    
    # Step 1: Zero out s (m elements) and q (n elements)
    # Step 2: Loop over i from 0 to n-1:
    #   Load r_i = r[i]
    #   For j from 0 to m-1:
    #     s[j] += A[i*m+j] * r_i
    #   For j from 0 to m-1:
    #     q[i] += A[i*m+j] * p[j]
    
    # To avoid double-loading A, in the inner loop over j, do both accumulations.
    
    # Let's zero s and q first.
    
    # Zero s[0..m-1]
    mov  %r16, %rax           # s
    mov  %r13, %rcx           # m
    .align 4
zero_s_arr:
    test %rcx, %rcx
    jle  zero_s_arr_done
    cmp  $1, %rcx
    je   zero_s_arr_last
    cmp  $2, %rcx
    je   zero_s_arr_two
    cmp  $3, %rcx
    je   zero_s_arr_three
    # At least 4
    xorpd %xmm1, %xmm1
    movapd %xmm1, (%rax)
    movapd %xmm1, 16(%rax)
    addq  $32, %rax
    subq  $4, %rcx
    jmp  zero_s_arr
zero_s_arr_three:
    xorpd %xmm1, %xmm1
    movapd %xmm1, (%rax)
    addq  $16, %rax
    subq  $2, %rcx
    jmp  zero_s_arr_two
zero_s_arr_two:
    xorpd %xmm1, %xmm1
    movapd %xmm1, (%rax)
    subq  $1, %rcx
    jmp  zero_s_arr_last
zero_s_arr_last:
    xorpd %xmm1, %xmm1
    movsd  %xmm1, (%rax)
    subq  $1, %rcx
    jmp  zero_s_arr
zero_s_arr_done:
    
    # Zero q[0..n-1]
    mov  %r17, %rax           # q
    mov  %r14, %rcx           # n
    .align 4
zero_q_arr:
    test %rcx, %rcx
    jle  zero_q_arr_done
    cmp  $1, %rcx
    je   zero_q_arr_last
    cmp  $2, %rcx
    je   zero_q_arr_two
    cmp  $3, %rcx
    je   zero_q_arr_three
    xorpd %xmm1, %xmm1
    movapd %xmm1, (%rax)
    movapd %xmm1, 16(%rax)
    addq  $32, %rax
    subq  $4, %rcx
    jmp  zero_q_arr
zero_q_arr_three:
    xorpd %xmm1, %xmm1
    movapd %xmm1, (%rax)
    addq  $16, %rax
    subq  $2, %rcx
    jmp  zero_q_arr_two
zero_q_arr_two:
    xorpd %xmm1, %xmm1
    movapd %xmm1, (%rax)
    subq  $1, %rcx
    jmp  zero_q_arr_last
zero_q_arr_last:
    xorpd %xmm1, %xmm1
    movsd  %xmm1, (%rax)
    subq  $1, %rcx
    jmp  zero_q_arr
zero_q_arr_done:
    
    # Main loop: for i = 0 to n-1
    #   row_start = A + i*m*8
    #   r_i = r[i]
    #   q_i = 0
    #   for j = 0 to m-1:
    #     a_val = A[row_start + j*8]
    #     s[j] += a_val * r_i
    #     q_i   += a_val * p[j]
    #   q[i] = q_i
    
    # Register usage:
    # %r13 = m, %r14 = n, %r15 = A, %r16 = s, %r17 = q, %r18 = p, %r12 = r
    # %rax = row pointer, %rcx = i counter, %rdx = j counter
    # %xmm1 = r_i, %xmm2 = a_val, %xmm3 = s_val, %xmm4 = p_val, %xmm5 = q_accum
    
    mov  $0, %rcx             # i = 0
    
    .align 4
main_loop:
    cmp  %r14, %rcx
    jge  main_loop_done
    
    # Compute row_start = A + i * m * 8
    mov  %rcx, %rdx
    imul %r13, %rdx           # rdx = i * m
    sal  %rdx, 3              # rdx = i * m * 8
    lea  (%r15, %rdx), %rax   # rax = &A[i*m]
    
    # Load r_i = r[i]
    lea  (%r12, %rcx, 8), %rdx
    movsd (%rdx), %xmm1       # xmm1 = r[i]
    
    # Initialize q accumulator
    xorpd %xmm5, %xmm5        # xmm5 = 0 (q accumulator)
    
    # Inner loop over j = 0 to m-1
    xor  %rdx, %rdx           # j = 0
    
    .align 4
inner_loop:
    cmp  %r13, %rdx
    jge  inner_loop_done
    
    # Load A[i*m + j]
    lea  (%rax, %rdx, 8), %rsi
    movsd (%rsi), %xmm2       # xmm2 = A[i*m+j]
    
    # s[j] += A[i*m+j] * r_i
    movapd %xmm2, %xmm3
    mulsd  %xmm1, %xmm3       # xmm3 = A[i*m+j] * r_i
    lea  (%r16, %rdx, 8), %rsi
    movsd (%rsi), %xmm4
    addsd  %xmm3, %xmm4       # xmm4 = s[j] + A[i*m+j]*r_i
    movsd  %xmm4, (%rsi)
    
    # q_i += A[i*m+j] * p[j]
    lea  (%r18, %rdx, 8), %rsi
    movsd (%rsi), %xmm4
    mulsd  %xmm2, %xmm4       # xmm4 = A[i*m+j] * p[j]
    addsd  %xmm4, %xmm5       # xmm5 += A[i*m+j]*p[j]
    
    inc  %rdx
    jmp  inner_loop
    
    inner_loop_done:
    
    # Store q[i]
    lea  (%r17, %rcx, 8), %rsi
    movsd  %xmm5, (%rsi)
    
    inc  %rcx
    jmp  main_loop
    
    main_loop_done:
    
    leave
    ret

.size bicg, .-bicg
