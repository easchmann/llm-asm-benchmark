    .code64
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
    shr $2, rcx           # rcx = n / 4
    mov rax, r12
    and $3, rax           # rax = n % 4

    test rcx, rcx
    jz .Ltail

.Lmain_loop:
    mov (r13), r8
    mov 8(r13), r9
    mov 16(r13), r10
    mov 24(r13), r11

    mov (r15, r8, 8), rbx
    mov (r15, r9, 8), rax
    mov (r15, r10, 8), rdi
    mov (r15, r11, 8), rsi

    add $1, rbx
    add $1, rax
    add $1, rdi
    add $1, rsi

    mov rbx, (r15, r8, 8)
    mov rax, (r15, r9, 8)
    mov rdi, (r15, r10, 8)
    mov rsi, (r15, r11, 8)

    add $32, r13
    dec rcx
    jnz .Lmain_loop

.Ltail:
    test rax, rax
    jz .Ldone

.Ltail_loop:
    mov (r13), r8
    mov (r15, r8, 8), rbx
    add $1, rbx
    mov rbx, (r15, r8, 8)
    add $8, r13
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
