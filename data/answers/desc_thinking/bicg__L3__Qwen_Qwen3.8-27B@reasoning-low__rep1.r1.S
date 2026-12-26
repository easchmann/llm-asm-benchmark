    .globl bicg
    .type bicg, @function

bicg:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r11, [rsp+56]     # r11 = r (7th arg)
    mov rbx, rdi          # rbx = m
    mov r12, rsi          # r12 = n
    mov r13, rdx          # r13 = A
    mov r14, rcx          # r14 = s
    mov r15, r8           # r15 = q
    mov rbp, r9           # rbp = p

    mov r10, rbx
    shl r10, 3            # r10 = m * 8 (row stride in bytes)

    ; ========== Part 1: q = A * p ==========
    mov rax, r13          # rax = row pointer (starts at A)
    mov rsi, r15          # rsi = q pointer
    mov rdx, r12          # rdx = row counter (n)

.Lq_outer:
    vpxorq ymm0, ymm0, ymm0
    mov r9, rbx           # r9 = m (elements remaining in row)
    xor r8, r8            # r8 = byte offset

    .Lq_loop4:
        cmp r9, 4
        jb .Lq_tail
        vmovupd ymm2, [rax + r8]
        vmovupd ymm3, [rbp + r8]
        vmulpd ymm2, ymm2, ymm3
        vaddpd ymm0, ymm0, ymm2
        add r8, 32
        sub r9, 4
        jmp .Lq_loop4

    .Lq_tail:
        test r9, r9
        jz .Lq_reduce
        vmovsd xmm2, [rax + r8]
        vmulsd xmm2, xmm2, [rbp + r8]
        vaddsd xmm0, xmm0, xmm2
        add r8, 8
        dec r9
        test r9, r9
        jz .Lq_reduce
        vmovsd xmm2, [rax + r8]
        vmulsd xmm2, xmm2, [rbp + r8]
        vaddsd xmm0, xmm0, xmm2
        add r8, 8
        dec r9
        test r9, r9
        jz .Lq_reduce
        vmovsd xmm2, [rax + r8]
        vmulsd xmm2, xmm2, [rbp + r8]
        vaddsd xmm0, xmm0, xmm2

    .Lq_reduce:
        vextractf128 xmm2, ymm0, 1
        vaddpd xmm0, xmm0, xmm2
        vshufpd xmm2, xmm0, xmm0, $1
        vaddpd xmm0, xmm0, xmm2
        vmovsd [rsi], xmm0

        add rsi, 8
        add rax, r10
        dec rdx
        jnz .Lq_outer

    ; ========== Part 2: s = A^T * r ==========
    # Zero s[0..m-1]
    vpxorq ymm0, ymm0, ymm0
    mov rax, r14          # rax = s pointer
    mov r9, rbx           # r9 = m
    xor r8, r8            # r8 = byte offset

    .Lzero4:
        cmp r9, 4
        jb .Lzero_tail
        vmovupd [rax + r8], ymm0
        add r8, 32
        sub r9, 4
        jmp .Lzero4
    .Lzero_tail:
        test r9, r9
        jz .Lzero_done
        vmovsd [rax + r8], xmm0
        add r8, 8
        dec r9
        jmp .Lzero_tail
    .Lzero_done:

    # Accumulate: for each row i, s += A_row_i * r[i]
    mov rax, r13          # rax = row pointer (A)
    mov rsi, r11          # rsi = r pointer
    mov rdx, r12          # rdx = row counter (n)

    .Ls_outer:
        vbroadcastsd ymm0, [rsi]
        mov r9, rbx
        xor r8, r8

        .Ls_loop4:
            cmp r9, 4
            jb .Ls_tail
            vmovupd ymm2, [rax + r8]
            vmulpd ymm2, ymm2, ymm0
            vmovupd ymm3, [r14 + r8]
            vaddpd ymm3, ymm3, ymm2
            vmovupd [r14 + r8], ymm3
            add r8, 32
            sub r9, 4
            jmp .Ls_loop4

        .Ls_tail:
            test r9, r9
            jz .Ls_row_done
            vmovsd xmm2, [rax + r8]
            vmulsd xmm2, xmm2, xmm0
            vmovsd xmm3, [r14 + r8]
            vaddsd xmm3, xmm3, xmm2
            vmovsd [r14 + r8], xmm3
            add r8, 8
            dec r9
            jmp .Ls_tail
        .Ls_row_done:

        add rax, r10
        add rsi, 8
        dec rdx
        jnz .Ls_outer

    # Epilogue
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .size bicg, .-bicg
