    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V ABI:
    #   rdi = n
    #   rsi = a
    #   rdx = out

    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %r13     # r13 = n
    mov     %rsi, %rbx     # rbx = a
    mov     %rdx, %r12     # r12 = out

    # Scalar loop for prefix sum
    # We process one element at a time.
    # running_total is kept in r14... but we only saved rbx, r12, r13.
    # Let me save one more register or use a different approach.

    # Let me save r14 as well, or just use memory. Actually, let me save all
    # callee-saved registers I need.

    # For now, let me use a simpler approach: keep running total on stack
    # or in a callee-saved register. Let me add push/pop for r14.

    # Actually, I already pushed rbx, r12, r13. I can use r14, r15, r11, r10, rcx, r8, r9
    # which are caller-saved. But the loop is tight, so using caller-saved is fine
    # as long as I don't call anything.

    # Let me use rcx as running total.
    xor     %rcx, %rcx     # running total = 0

.Lloop:
    test    %r13, %r13
    jz      .Ldone

    mov     (%rbx), %rax    # load a[i]
    add     %rcx, %rax      # rax = running_total + a[i] = prefix_sum[i]
    mov     %rax, (%r12)    # store to out[i]
    mov     %rax, %rcx      # update running total

    add     $8, %rbx        # a += 1
    add     $8, %r12        # out += 1
    dec     %r13            # n--

    jmp     .Lloop

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size prefix_sum, .-prefix_sum
