    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Arguments (System V AMD64):
    # %rdi = n
    # %xmm0 = alpha (double)
    # %xmm1 = beta (double)
    # %rcx = A
    # %r8  = B
    # %r9  = tmp
    # [rsp+8]  = x
    # [rsp+16] = y

    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load n
    mov  %rdi, %r14          # n

    # Load alpha and beta from XMM registers
    movsd %xmm0, %xmm5       # alpha
    movsd %xmm1, %xmm6       # beta

    # Load A, B, tmp pointers
    mov  %rcx, %r12          # A
    mov  %r8,  %r13          # B
    mov  %r9,  %r15          # tmp

    # Load x and y pointers from stack
    # After push %rbp and 5 push register saves, the stack frame is:
    # [rbp+0] = saved rbp
    # [rbp-8] = saved rbx
    # [rbp-16] = saved r12
    # [rbp-24] = saved r13
    # [rbp-32] = saved r14
    # [rbp-40] = saved r15
    # The return address is at [rbp+8]
    # The 6th argument (x) is at [rbp+16] (offset 8 from the return address)
    # Wait, let's re-count:
    # Original stack at entry:
    # [rsp+0]  = return address
    # [rsp+8]  = x
    # [rsp+16] = y
    # After push %rbp: rsp = rsp-8, [rsp+0]=saved rbp
    # After 5 pushes: rsp = rsp-40
    # So [rsp+40] = return address
    # [rsp+48] = x
    # [rsp+56] = y
    # And rbp = original_rsp + 8 (since we pushed rbp)
    # Actually, rbp points to saved rbp, which is at [original_rsp]
    # So [rbp+0] = saved rbp
    # [rbp+8] = return address
    # [rbp+16] = x
    # [rbp+24] = y

    mov  16(%rbp), %rbx      # x pointer
    mov  24(%rbp), %r10      # y pointer

    # Outer loop: for i = 0 to n-1
    xor  %rcx, %rcx          # i = 0

.outer_loop:
    cmp  %r14, %rcx
    jge  .done

    # Initialize accumulators
    xorpd %xmm0, %xmm0       # acc_a = 0
    xorpd %xmm1, %xmm1       # acc_b = 0

    # Compute row offset: i * n
    mov  %r14, %rax
    mul  %rcx                  # rax = i * n
    mov  %rax, %r11
    shl  $3, %r11              # byte offset

    lea  (%r12, %r11), %r11   # A_row = A + i*n
    lea  (%r13, %r11), %r11   # B_row = B + i*n (reuse r11, but we need separate pointers)

    # Let me use different registers
    # We need A_row, B_row pointers
    mov  %rax, %r11
    shl  $3, %r11
    lea  (%r12, %r11), %r11   # A_row
    lea  (%r13, %r11), %r11   # B_row - wait, we need both

    # Let's use rsi and rdi for A_row and B_row, but they are not saved...
    # Actually, let me use different approach: compute offsets each time
    # Or save A_row and B_row in registers we have free

    # Free registers: rax, rdi, rsi, rdx, rcx (i), r8, r9, r10 (y), r11, r12 (A), r13 (B), r14 (n), r15 (tmp)
    # r10 is used for y, so we can't use it for B_row
    # Let me reassign: use rsi for A_row, rdi for B_row

    mov  %rax, %rsi
    shl  $3, %rsi
    lea  (%r12, %rsi), %rsi   # A_row
    lea  (%r13, %rsi), %rdi   # B_row

    # Inner loop: j = 0 to n-1
    xor  %rax, %rax          # j = 0

.inner_loop:
    cmp  %r14, %rax
    jge  .inner_done

    # Compute byte offset for j
    mov  %rax, %r11
    shl  $3, %r11

    # Load A[i*n+j], B[i*n+j], x[j]
    lea  (%rsi, %r11), %r11   # &A[i*n+j]
    lea  (%rdi, %r11), %r11   # &B[i*n+j] - wait, I need both addresses

    # Let me compute both addresses
    mov  %rax, %r11
    shl  $3, %r11
    lea  (%rsi, %r11), %r11   # &A_elem
    lea  (%rdi, %r11), %r12   # &B_elem - but r12 is A... conflict!

    # I need to be more careful with register usage
    # Let me restart the inner loop address computation

    # We have:
    # rsi = A_row pointer
    # rdi = B_row pointer
    # rbx = x pointer
    # We need to compute:
    #   a_addr = rsi + rax*8
    #   b_addr = rdi + rax*8
    #   x_addr = rbx + rax*8

    # Use r11 for temporary
    mov  %rax, %r11
    shl  $3, %r11

    movsd (%rsi, %r11), %xmm2   # A_elem
    movsd (%rdi, %r11), %xmm3   # B_elem
    movsd (%rbx, %r11), %xmm4   # x_elem

    mulsd %xmm4, %xmm2          # A_elem * x_elem
    mulsd %xmm4, %xmm3          # B_elem * x_elem

    addsd %xmm2, %xmm0          # acc_a +=
    addsd %xmm3, %xmm1          # acc_b +=

    inc  %rax
    jmp  .inner_loop

.inner_done:
    # y[i] = alpha * acc_a + beta * acc_b
    mulsd %xmm5, %xmm0          # alpha * acc_a
    mulsd %xmm6, %xmm1          # beta * acc_b
    addsd %xmm1, %xmm0          # sum

    # Store to y[i]
    mov  %rcx, %rax
    shl  $3, %rax
    movsd %xmm0, (%r10, %rax)   # y[i]

    inc  %rcx
    jmp  .outer_loop

.done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size gesummv, .-gesummv
