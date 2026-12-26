    .text
    .globl spmv
    .type spmv, @function

spmv:
    push rbp
    mov rbp, rsp
    push rbx
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi            # nrows
    mov r13, rdx            # rowptr
    mov r14, rcx            # col
    mov r15, r8             # val
    mov r11, r9             # x
    mov r10, [rbp+16]       # y

    xor rbx, rbx            # i = 0

.row_loop:
    cmp rbx, r12
    jae .done

    mov rax, [r13 + rbx*8]       # rowptr[i]
    lea rdx, [rax*8]             # rdx = rowptr[i] * 8 (byte offset into col/val)
    mov rcx, [r13 + rbx*8 + 8]   # rowptr[i+1]
    lea rcx, [rcx*8]             # rcx = rowptr[i+1] * 8

    vxorpd ymm0, ymm0, ymm0     # ymm0 = 0 (accumulator)

    # Compute number of full groups of 4
    mov rsi, rcx
    sub rsi, rdx                  # byte range
    shr rsi, 5                    # divide by 32 => number of 4-element groups

.group4_loop:
    test rsi, rsi
    jz .rem_loop

    vmovdqu ymm1, [r14 + rdx]       # load 4 column indices
    vgatherqpd ymm2, [r11 + ymm1*8] # gather x[col[k..k+3]]
    vmovupd ymm3, [r15 + rdx]       # load 4 values
    vmulpd ymm2, ymm2, ymm3         # val * x[col]
    vaddpd ymm0, ymm0, ymm2         # accumulate

    add rdx, 32
    dec rsi
    jmp .group4_loop

.rem_loop:
    cmp rdx, rcx
    jge .end_inner

    mov rax, [r14 + rdx]            # col[k]
    movsd xmm1, [r15 + rdx]        # val[k]
    movsd xmm2, [r11 + rax*8]      # x[col[k]]
    vmulpd xmm1, xmm1, xmm2
    vaddpd ymm0, ymm0, xmm1
    add rdx, 8
    jmp .rem_loop

.end_inner:
    # Reduce ymm0 = {a, b, c, d} to scalar a+b+c+d
    vextractf128 xmm1, ymm0, 1    # xmm1 = {c, d}
    vaddpd xmm0, xmm0, xmm1       # xmm0 = {a+c, b+d}
    vhaddpd xmm0, xmm0, xmm0     # xmm0[0] = a+b+c+d

    movsd [r10 + rbx*8], xmm0    # y[i] = sum

    inc rbx
    jmp .row_loop

.done:
    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop rbx
    pop rbp
    ret

    .size spmv, .-spmv
