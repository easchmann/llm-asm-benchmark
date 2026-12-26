    .section .text
    .globl histogram
    .type histogram, @function
    .size histogram, . - histogram

histogram:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rax

    mov r12, rdi          # r12 = n
    mov r13, rsi          # r13 = data
    mov r14, rdx          # r14 = nbins
    mov r15, rcx          # r15 = hist

    # --- Zero histogram: nbins * 8 bytes ---
    mov rdi, r15
    mov rcx, r14
    xor rax, rax
    rep stosq

    # --- Main loop: hist[data[i]]++ (unrolled by 4) ---
    mov rcx, r12
    shr rcx, 2            # rcx = n / 4
    mov rax, r12
    and rax, 3            # rax = n % 4

    test rcx, rcx
    jz .Ltail

.Lmain_loop:
    mov r8,  (r13)
    mov r9,  8(r13)
    mov r10, 16(r13)
    mov r11, 24(r13)

    mov rbx, (r15 + r8*8)
    mov rax, (r15 + r9*8)
    mov rdi, (r15 + r10*8)
    mov rsi, (r15 + r11*8)

    add rbx, 1
    add rax, 1
    add rdi, 1
    add rsi, 1

    mov (r15 + r8*8),  rbx
    mov (r15 + r9*8),  rax
    mov (r15 + r10*8), rdi
    mov (r15 + r11*8), rsi

    add r13, 32
    dec rcx
    jnz .Lmain_loop

.Ltail:
    test rax, rax
    jz .Ldone

.Ltail_loop:
    mov r8,  (r13)
    mov rbx, (r15 + r8*8)
    add rbx, 1
    mov (r15 + r8*8), rbx
    add r13, 8
    dec rax
    jnz .Ltail_loop

.Ldone:
    pop rax
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
