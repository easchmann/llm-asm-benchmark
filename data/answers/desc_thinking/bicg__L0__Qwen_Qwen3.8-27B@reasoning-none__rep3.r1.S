    .globl bicg
    .type bicg, @function

bicg:
    # System V x86-64 calling convention
    # rdi = m
    # rsi = n
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8  = q (double *)
    # r9  = p (const double *)
    # [rsp+8] = r (const double *)

    # Save callee-saved registers
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r11
    sub rsp, 16

    # After pushes: 7 pushes = 56 bytes, plus sub 16 = 72 total
    # orig_rsp = rsp + 72
    # 7th arg at orig_rsp + 8 = rsp + 80

    mov r12, rdi          # r12 = m
    mov r13, rsi          # r13 = n
    mov r14, rdx          # r14 = A
    mov r15, rcx          # r15 = s
    mov rbp, r8           # rbp = q
    mov rbx, r9           # rbx = p
    mov r11, [rsp+80]     # r11 = r

    # Zero out s[0..m-1]
    mov rcx, r12          # rcx = m (counter)
    test rcx, rcx
    jle .s_zero_done

    # Zero in chunks of 2 doubles (16 bytes) using xmm
    xorps xmm0, xmm0
    mov rcx, r12
    and rax, rcx, ~1      # rax = largest even <= rcx
    mov rsi, rax          # rsi = number of pairs to zero
    mov rdi, r15          # rdi = current write pointer

    test rsi, rsi
    jle .s_zero_tail

.zero_loop:
    movq [rdi], xmm0
    movq [rdi+8], xmm0
    add rdi, 16
    dec rsi
    jne .zero_loop

.s_zero_tail:
    # Handle odd remaining element if any
    cmp rcx, rax
    jle .s_zero_done
    movq [rdi], xmm0

.s_zero_done:

    # Main loop: for i = 0 to n-1
    xor rsi, rsi          # rsi = i
    test rsi, rsi
    jge .main_loop_start

.main_loop_start:
    cmp rsi, r13
    jge .done

    # q[i] = 0.0
    xorps xmm0, xmm0
    movsd [rbp + rsi*8], xmm0

    # Load r[i]
    movsd xmm5, [r11 + rsi*8]

    # Compute pointer to A[i*m]
    mov rdi, rsi
    imul rdi, r12         # rdi = i * m
    shl rdi, 3            # rdi = i * m * 8
    lea rdi, [r14 + rdi]  # rdi = &A[i*m]

    # Inner loop: for j = 0 to m-1
    xor rcx, rcx          # rcx = j
    test rcx, rcx
    jge .inner_loop_start

.inner_loop_start:
    cmp rcx, r12
    jge .inner_done

    # Load A[i*m + j]
    movsd xmm0, [rdi + rcx*8]

    # s[j] += r[i] * A[i*m + j]
    movsd xmm1, [r15 + rcx*8]
    mulsd xmm0, xmm5      # xmm0 = A[i*m+j] * r[i]
    addsd xmm1, xmm0
    movsd [r15 + rcx*8], xmm1

    # q[i] += A[i*m + j] * p[j]
    movsd xmm2, [rbx + rcx*8]
    mulsd xmm0, xmm2      # xmm0 = A[i*m+j] * p[j]
    movsd xmm3, [rbp + rsi*8]
    addsd xmm3, xmm0
    movsd [rbp + rsi*8], xmm3

    inc rcx
    jmp .inner_loop_start

.inner_done:
    inc rsi
    jmp .main_loop_start

.done:
    # Epilogue
    add rsp, 16
    pop r11
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .size bicg, .-bicg
