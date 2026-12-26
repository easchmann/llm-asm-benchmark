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
    # 7th arg (r) is at stack [old_rsp + 8]
    
    push %rbp
    mov  %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r16
    push %r17
    push %r18
    sub  $8, %rsp             # align stack to 16 bytes
    
    # After prologue, we've pushed: rbp, r12-r18 (7 regs) = 8*8 = 64 bytes
    # plus sub $8 = 72 bytes total from original rsp
    # Original rsp + 8 (7th arg) is now at current rsp + 72 + 8 = current rsp + 80
    mov  80(%rsp), %r12       # r pointer
    mov  %rdi, %r13           # m
    mov  %rsi, %r14           # n
    mov  %rdx, %r15           # A
    mov  %rcx, %r16           # s
    mov  %r8,  %r17           # q
    mov  %r9,  %r18           # p
    
    # Zero out s[0..m-1]
    mov  %r16, %rax           # s
    mov  %r13, %rcx           # m
    xorpd %xmm0, %xmm0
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
    movapd %xmm0, (%rax)
    movapd %xmm0, 16(%rax)
    addq  $32, %rax
    subq  $4, %rcx
    jmp  zero_s_arr
zero_s_arr_three:
    movapd %xmm0, (%rax)
    addq  $16, %rax
    subq  $2, %rcx
    jmp  zero_s_arr_two
zero_s_arr_two:
    movapd %xmm0, (%rax)
    subq  $1, %rcx
    jmp  zero_s_arr_last
zero_s_arr_last:
    movsd  %xmm0, (%rax)
    subq  $1, %rcx
    jmp  zero_s_arr
zero_s_arr_done:
    
    # Zero out q[0..n-1]
    mov  %r17, %rax           # q
    mov  %r14, %rcx           # n
    xorpd %xmm0, %xmm0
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
    movapd %xmm0, (%rax)
    movapd %xmm0, 16(%rax)
    addq  $32, %rax
    subq  $4, %rcx
    jmp  zero_q_arr
zero_q_arr_three:
    movapd %xmm0, (%rax)
    addq  $16, %rax
    subq  $2, %rcx
    jmp  zero_q_arr_two
zero_q_arr_two:
    movapd %xmm0, (%rax)
    subq  $1, %rcx
    jmp  zero_q_arr_last
zero_q_arr_last:
    movsd  %xmm0, (%rax)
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
    
    add  $8, %rsp
    pop  %r18
    pop  %r17
    pop  %r16
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    ret

.size bicg, .-bicg
