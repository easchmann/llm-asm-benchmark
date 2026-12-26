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
    # 7th arg (r) is at stack [%rsp + 8] (before any push)
    
    push %rbp
    mov  %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r16
    push %r17
    push %r18
    sub  $16, %rsp            # align stack to 16 bytes (total push = 7*8 + 16 = 72, 72 % 16 = 8, so we need extra 8 to align)
    # Actually: push rbp (8), then 7 pushes (56) = 64, 64 % 16 = 0. So after push rbp and 7 pushes, rsp is 16-aligned if it was before.
    # But the 7th argument was at old_rsp + 8. After push rbp, it's at rsp + 8. Then we pushed 7 more registers, so it's at rsp + 8 + 56 = rsp + 64.
    # Wait, let me recalculate. Initially rsp points to the stack frame. The 7th argument is at [rsp + 8].
    # push rbp: rsp -= 8, [rsp+8] = old rbp. The 7th arg is now at [rsp + 16].
    # Then we push r12..r18 (7 registers): rsp -= 56. The 7th arg is now at [rsp + 16 + 56] = [rsp + 72].
    # To access it cleanly, let's just load it before all the pushes or use a different approach.
    
    # Let me reload the 7th argument. Before the push rbp, it was at [rsp+8]. 
    # Let me restructure to load r pointer first.
    
    # Actually, let me just redo the prologue more carefully.
    
    # Let me try a different approach: save r pointer to a register early.
    # But I already pushed. Let me just compute the correct offset.
    
    # After: push rbp, push r12, push r13, push r14, push r15, push r16, push r17, push r18, sub $16
    # Total space used from original rsp: 8 (rbp) + 7*8 (r12-r18) + 16 = 8 + 56 + 16 = 80 bytes
    # Original rsp + 8 (7th arg) is now at current rsp + 80
    # So the 7th arg is at [rsp + 80]
    
    # But wait, I did sub $16 after the pushes. So:
    # push rbp: rsp -= 8
    # push r12: rsp -= 8
    # push r13: rsp -= 8
    # push r14: rsp -= 8
    # push r15: rsp -= 8
    # push r16: rsp -= 8
    # push r17: rsp -= 8
    # push r18: rsp -= 8
    # sub $16: rsp -= 16
    # Total: rsp decreased by 8 + 56 + 16 = 80
    # The 7th arg was at original_rsp + 8. Now original_rsp = current_rsp + 80.
    # So 7th arg is at current_rsp + 80 + 8 = current_rsp + 88.
    
    mov  QWORD PTR [rsp+88], %r12   # r pointer
    mov  %rdi, %r13                # m
    mov  %rsi, %r14                # n
    mov  %rdx, %r15                # A
    mov  %rcx, %r16                # s
    mov  %r8,  %r17                # q
    mov  %r9,  %r18                # p
    
    # Zero out s[0..m-1]
    mov  %r16, %rax           # s
    mov  %r13, %rcx           # m
    xorpd %xmm1, %xmm1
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
    movapd %xmm1, (%rax)
    movapd %xmm1, 16(%rax)
    addq  $32, %rax
    subq  $4, %rcx
    jmp  zero_s_arr
zero_s_arr_three:
    movapd %xmm1, (%rax)
    addq  $16, %rax
    subq  $2, %rcx
    jmp  zero_s_arr_two
zero_s_arr_two:
    movapd %xmm1, (%rax)
    subq  $1, %rcx
    jmp  zero_s_arr_last
zero_s_arr_last:
    movsd  %xmm1, (%rax)
    subq  $1, %rcx
    jmp  zero_s_arr
zero_s_arr_done:
    
    # Zero out q[0..n-1]
    mov  %r17, %rax           # q
    mov  %r14, %rcx           # n
    xorpd %xmm1, %xmm1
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
    # At least 4
    movapd %xmm1, (%rax)
    movapd %xmm1, 16(%rax)
    addq  $32, %rax
    subq  $4, %rcx
    jmp  zero_q_arr
zero_q_arr_three:
    movapd %xmm1, (%rax)
    addq  $16, %rax
    subq  $2, %rcx
    jmp  zero_q_arr_two
zero_q_arr_two:
    movapd %xmm1, (%rax)
    subq  $1, %rcx
    jmp  zero_q_arr_last
zero_q_arr_last:
    movsd  %xmm1, (%rax)
    subq  $1, %rcx
    jmp  zero_q_arr
zero_q_arr_done:
    
    # Main loop: for i = 0 to n-1
    mov  $0, %rcx             # i = 0
    
    .align 4
main_loop:
    cmp  %r14, %rcx
    jge  main_loop_done
    
    # Compute row_start = A + i * m * 8
    mov  %rcx, %rdx
    imul %r13, %rdx           # rdx = i * m
    shl  $3, %rdx             # rdx = i * m * 8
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
    
    add  $16, %rsp
    pop  %r18
    pop  %r17
    pop  %r16
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    leave
    ret

.size bicg, .-bicg
