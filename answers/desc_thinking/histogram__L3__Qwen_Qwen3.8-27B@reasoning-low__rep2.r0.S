	.text
	.globl histogram
	.type histogram, @function

histogram:
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    push %rbx
    push %r12
    push %r13
    push %r14

    mov  %rdi, %r12      # r12 = n
    mov  %rsi, %r13      # r13 = data (current pointer)
    mov  %rcx, %rbx      # rbx = hist

    # --- Phase 1: zero hist[0 .. nbins-1] ---
    mov  %rbx, %rdi      # destination
    mov  %rdx, %rcx      # count = nbins
    xor  %rax, %rax      # value = 0
    rep stosq

    # --- Phase 2: count occurrences (unrolled by 4) ---
    mov  %r12, %rax      # rax = remaining element count

.loop4:
    cmpq $4, %rax
    jb   .tail
    mov  (%r13),        %r8
    mov  8(%r13),       %r9
    mov  16(%r13),      %r10
    mov  24(%r13),      %r11
    incq (%rbx, %r8, 8)
    incq (%rbx, %r9, 8)
    incq (%rbx, %r10, 8)
    incq (%rbx, %r11, 8)
    addq $32, %r13
    subq $4,  %rax
    jmp  .loop4

.tail:
    testq %rax, %rax
    je    .done
.tail_loop:
    mov  (%r13), %r8
    incq (%rbx, %r8, 8)
    addq $8, %r13
    decq %rax
    jnz  .tail_loop

.done:
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

	.size histogram, .-histogram
