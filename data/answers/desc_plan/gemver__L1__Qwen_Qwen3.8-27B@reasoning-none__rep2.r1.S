	.text
	.globl gemver
	.type gemver, @function

# System V ABI:
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rcx = A
# r8  = u1
# r9  = v1
# [rsp+8]  = v2
# [rsp+16] = u2
# [rsp+24] = w
# [rsp+32] = x
# [rsp+40] = y
# [rsp+48] = z

gemver:
    # Prologue
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    push %r10

    # Save arguments
    mov %rdi, %r15   # r15 = n
    mov %rcx, %r12   # r12 = A
    mov %r8, %r13    # r13 = u1
    mov %r9, %r14    # r14 = v1
    
    # Save alpha and beta
    movapd %xmm0, %xmm12  # xmm12 = alpha
    movapd %xmm1, %xmm13  # xmm13 = beta
    
    # Load pointers from stack
    # After 8 pushes, rsp has moved 64 bytes.
    # Original arguments were:
    # [orig_rsp + 0] = return addr
    # [orig_rsp + 8] = v2
    # [orig_rsp + 16] = u2
    # [orig_rsp + 24] = w
    # [orig_rsp + 32] = x
    # [orig_rsp + 40] = y
    # [orig_rsp + 48] = z
    # Current rsp = orig_rsp - 64.
    # So orig_rsp = rsp + 64.
    # v2 is at (rsp + 64 + 8) = rsp + 72
    # u2 is at (rsp + 64 + 16) = rsp + 80
    # w is at (rsp + 64 + 24) = rsp + 88
    # x is at (rsp + 64 + 32) = rsp + 96
    # y is at (rsp + 64 + 40) = rsp + 104
    # z is at (rsp + 64 + 48) = rsp + 112

    mov 72(%rsp), %rbx     # rbx = v2
    mov 80(%rsp), %r11     # r11 = u2
    mov 88(%rsp), %r10     # r10 = w
    mov 96(%rsp), %r9      # r9 = x
    mov 104(%rsp), %r8     # r8 = y
    mov 112(%rsp), %rsi    # rsi = z (Using rsi instead of rcx to free rcx for counters)

    # Register Map:
    # r15 = n
    # r12 = A
    # r13 = u1
    # r14 = v1
    # rbx = v2
    # r11 = u2
    # r10 = w
    # r9  = x
    # r8  = y
    # rsi = z
    # xmm12 = alpha
    # xmm13 = beta

    # ---------------------------------------------------------
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # ---------------------------------------------------------
    
    # Outer loop over i (rows)
    mov %r15, %rcx        # rcx = i (counter)
    # n >= 1, so loop runs at least once

.step1_loop:
    # Load u1[i] and u2[i]
    movsd (%r13, %rcx, 8), %xmm0   # xmm0 = u1[i]
    movsd (%r11, %rcx, 8), %xmm1   # xmm1 = u2[i]
    
    # Calculate A_row pointer: A + i*n*8
    mov %r15, %rax
    imul %rcx, %rax     # rax = i * n
    shl $3, %rax        # rax = i * n * 8
    add %r12, %rax      # rax = A + i*n*8
    
    # Inner loop j
    mov %r15, %rdx      # rdx = j counter (counting down? no, up. Let's use remaining count)
    # Let's use a remaining count approach for easier tail handling
    mov %r15, %r11      # r11 was u2, but we can reuse it as counter? No, we need u2 pointer? 
    # Wait, r11 holds u2 pointer. We need it for (%r11, %rcx, 8). 
    # We already loaded u2[i]. We don't need r11 anymore in this inner loop? 
    # Yes, u2[i] is in xmm1. So r11 is free for counter.
    # But wait, in Step 2 we need r11 for u2? No, Step 2 doesn't use u2.
    # So r11 is safe to use as counter here.
    
    mov %r15, %r11      # r11 = remaining j count

.step1_inner:
    cmp $2, %r11
    jb .step1_inner_tail # If < 2, go to tail (0 or 1 left)
    
    # Vector load 2 doubles
    # We need v1[j] and v2[j]. 
    # Current j index = r15 - r11.
    # Let's use a pointer instead for efficiency.
    # We didn't initialize pointers for v1/v2.
    # Let's calculate offset: offset = (r15 - r11) * 8.
    # Or simpler: use a pointer that we advance.
    # Let's restart inner loop setup with pointers.
    
    # This is getting messy with counters vs pointers. 
    # Let's use pointers for v1, v2 and A_row.
    
    # Backtrack: 
    # I will rewrite Step 1 more cleanly.
    
    jmp .step1_next_row # Placeholder to break and rewrite cleanly

    # --- Rewriting Step 1 cleanly ---
    
    # We are inside step1_loop with rcx = i.
    # u1[i] in xmm0, u2[i] in xmm1.
    # rax = A_row pointer.
    
    # Let's use rdi for v1_ptr, rsi for v2_ptr? 
    # rsi is z. We need z later. 
    # Let's use rdi for v1_ptr, and calculate v2_ptr? 
    # Or use stack? 
    # Let's use rdi for v1 pointer.
    # We need another reg for v2. 
    # rdx is free.
    
    mov %r14, %rdi      # rdi = v1
    mov %rbx, %rdx      # rdx = v2
    mov %rax, %rax      # rax is A_row (already set)
    
    # Loop n times
    mov %r15, %r11      # r11 = count

.step1_inner_v2:
    cmp $2, %r11
    jb .step1_inner_tail_v2
    
    # Load 2 doubles from v1
    movupd (%rdi), %xmm2
    # Load 2 doubles from v2
    movupd (%rdx), %xmm3
    
    # Broadcast u1[i] (xmm0) and u2[i] (xmm1)
    # xmm0 has u1 in low, high is garbage? movsd leaves high unchanged.
    # We must ensure high part is correct or use punpcklqdq.
    movapd %xmm0, %xmm4
    punpcklqdq %xmm0, %xmm4     # xmm4 = [u1, u1]
    movapd %xmm1, %xmm5
    punpcklqdq %xmm1, %xmm5     # xmm5 = [u2, u2]
    
    mulpd %xmm4, %xmm2          # xmm2 = u1 * v1
    mulpd %xmm5, %xmm3          # xmm3 = u2 * v2
    addpd %xmm3, %xmm2          # xmm2 = u1*v1 + u2*v2
    
    # Add to A
    movupd (%rax), %xmm6
    addpd %xmm2, %xmm6
    movupd %xmm6, (%rax)
    
    # Advance pointers
    add $16, %rdi
    add $16, %rdx
    add $16, %rax
    
    sub $2, %r11
    jmp .step1_inner_v2

.step1_inner_tail_v2:
    cmp $1, %r11
    je .step1_inner_tail_1_v2
    jmp .step1_next_row_v2

.step1_inner_tail_1_v2:
    # Scalar update
    movsd (%rdi), %xmm2   # v1[last]
    movsd (%rdx), %xmm3   # v2[last]
    
    # xmm0 = u1, xmm1 = u2
    mulsd %xmm2, %xmm0   # u1 * v1
    mulsd %xmm3, %xmm1   # u2 * v2
    addsd %xmm1, %xmm0   # sum
    
    movsd (%rax), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rax)
    
.step1_next_row_v2:
    inc %rcx
    cmp %r15, %rcx
    jne .step1_loop

    # ---------------------------------------------------------
    # Step 2: x += beta * (A^T * y)
    # ---------------------------------------------------------
    # x[i] += beta * sum_j A[j][i] * y[j]
    # Vectorize over i (2 at a time).
    
    mov %r15, %rcx        # rcx = i (step by 2)

.step2_loop:
    cmp %r15, %rcx
    jge .step2_tail
    
    # Initialize accumulator
    xorpd %xmm0, %xmm0    # xmm0 = [0, 0]
    
    # Inner loop over j
    mov %r15, %rdx        # rdx = j counter (count down)
    
    # Pointers:
    # A base for current i: A + i*8
    lea (%r12, %rcx, 8), %rax  # rax = A + i*8 (points to A[0][i])
    mov %r8, %rsi               # rsi = y_ptr (start of y)
    
    # Pre-compute stride for A: n*8
    mov %r15, %rdi
    shl $3, %rdi               # rdi = n*8

.step2_inner:
    test %rdx, %rdx
    jz .step2_inner_done
    
    # Load y[j]
    movsd (%rsi), %xmm1   # xmm1 = y[j]
    
    # Load A[j][i] and A[j][i+1]
    # They are at rax, rax+8
    movupd (%rax), %xmm2   # [A[j][i], A[j][i+1]]
    
    # Multiply and accumulate
    movapd %xmm1, %xmm3
    punpcklqdq %xmm1, %xmm3   # [y, y]
    
    mulpd %xmm3, %xmm2        # A * y
    addpd %xmm2, %xmm0        # acc += A * y
    
    # Advance pointers
    add $8, %rsi              # y_ptr += 8
    add %rdi, %rax            # A_ptr += n*8
    
    dec %rdx
    jmp .step2_inner

.step2_inner_done:
    # Update x[i], x[i+1]
    movupd (%r9, %rcx, 8), %xmm1  # x[i], x[i+1]
    
    # Multiply acc by beta (xmm13)
    mulpd %xmm13, %xmm0   # xmm0 = beta * acc
    
    addpd %xmm0, %xmm1    # x_new = x_old + beta*acc
    
    movupd %xmm1, (%r9, %rcx, 8)
    
    add $2, %rcx
    jmp .step2_loop

.step2_tail:
    # Handle last i if n is odd
    cmp %r15, %rcx
    je .step3_start
    
    # i = rcx
    xorpd %xmm0, %xmm0  # acc = 0 (scalar, low qword)
    mov %r15, %rdx      # j counter
    
    lea (%r12, %rcx, 8), %rax # p_a = A + i*8
    mov %r8, %rsi       # p_y = y
    mov %r15, %rdi      # stride = n
    shl $3, %rdi        # stride = n*8

.step2_tail_inner:
    test %rdx, %rdx
    jz .step2_tail_done
    
    movsd (%rsi), %xmm1  # y[j]
    movsd (%rax), %xmm2  # A[j][i]
    
    mulsd %xmm1, %xmm2   # A[j][i] * y[j]
    addsd %xmm2, %xmm0   # acc += ...
    
    add $8, %rsi
    add %rdi, %rax
    
    dec %rdx
    jmp .step2_tail_inner

.step2_tail_done:
    movsd (%r9, %rcx, 8), %xmm1
    mulsd %xmm13, %xmm0   # beta * acc
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rcx, 8)

.step3_start:
    # ---------------------------------------------------------
    # Step 3: x += z
    # ---------------------------------------------------------
    mov %r15, %rcx      # i = 0

.step3_loop:
    cmp %r15, %rcx
    jge .step3_tail
    
    movupd (%r9, %rcx, 8), %xmm0   # x[i], x[i+1]
    movupd (%rsi, %rcx, 8), %xmm1  # z[i], z[i+1] (rsi=z)
    addpd %xmm1, %xmm0
    movupd %xmm0, (%r9, %rcx, 8)
    
    add $2, %rcx
    jmp .step3_loop

.step3_tail:
    cmp %r15, %rcx
    je .step4_start
    
    movsd (%r9, %rcx, 8), %xmm0
    movsd (%rsi, %rcx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rcx, 8)

.step4_start:
    # ---------------------------------------------------------
    # Step 4: w += alpha * (A * x)
    # ---------------------------------------------------------
    mov %r15, %rcx      # i = 0

.step4_loop:
    cmp %r15, %rcx
    jge .step4_done
    
    xorpd %xmm0, %xmm0  # acc = [0, 0]
    
    # Calculate A_row
    mov %r15, %rax
    imul %rcx, %rax
    shl $3, %rax
    add %r12, %rax      # rax = A + i*n*8
    
    mov %r9, %rdx       # rdx = x_ptr
    mov %r15, %r11      # r11 = j count (using r11 as counter)

.step4_inner:
    cmp $2, %r11
    jb .step4_inner_tail
    
    movupd (%rax), %xmm1   # A[i][j], A[i][j+1]
    movupd (%rdx), %xmm2   # x[j], x[j+1]
    
    mulpd %xmm1, %xmm2
    addpd %xmm2, %xmm0
    
    add $16, %rax
    add $16, %rdx
    sub $2, %r11
    jmp .step4_inner

.step4_inner_tail:
    cmp $1, %r11
    je .step4_inner_tail_1
    jmp .step4_update_w

.step4_inner_tail_1:
    movsd (%rax), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0  # Add to low qword
    
.step4_update_w:
    # Horizontal sum of xmm0
    movapd %xmm0, %xmm1
    # Shift high to low? 
    # shufflepd $1, %xmm0, %xmm1 is invalid syntax in GAS?
    # GAS syntax: shufpd $imm, %src, %dst
    shufpd $1, %xmm0, %xmm1  # xmm1 = [xmm0[1], xmm0[0]]
    addpd %xmm0, %xmm1        # xmm1[0] = xmm0[0] + xmm0[1]
    
    # Multiply by alpha (xmm12)
    mulsd %xmm12, %xmm1       # xmm1[0] = alpha * sum
    
    # Add to w[i]
    movsd (%r10, %rcx, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r10, %rcx, 8)
    
    inc %rcx
    jmp .step4_loop

.step4_done:
    # Epilogue
    pop %r10
    pop %r11
    pop %r12
    pop %r13
    pop %r14
    pop %r15
    pop %rbx
    pop %rbp
    ret

	.size gemver, .-gemver
