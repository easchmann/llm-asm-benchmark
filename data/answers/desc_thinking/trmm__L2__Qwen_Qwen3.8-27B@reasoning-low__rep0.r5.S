.text
.globl trmm
.type trmm, @function
.size trmm, .-trmm

trmm:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12         # r12 = m
    mov    %rsi, %r13         # r13 = n
    mov    %rdx, %r14         # r14 = A
    mov    %rcx, %r15         # r15 = B
    movsd  %xmm0, %xmm15      # xmm15 = alpha
    vbroadcastsd %xmm15, %ymm15

    # Row strides in bytes
    mov    %r12, %r8
    shl    $3, %r8            # r8 = 8*m
    mov    %r13, %r9
    shl    $3, %r9            # r9 = 8*n

    # n_tail = n % 4
    mov    %r13, %r10
    and    $3, %r10

    mov    %r15, %rdx         # rdx = &B[0,0]
    xor    %eax, %eax          # i = 0
.Li:
    # rdx = &B[i,0]

    # k loop count = m - 1 - i
    mov    %r12, %rcx
    sub    %rax, %rcx
    dec    %rcx

    test   %rcx, %rcx
    jle    .Lscale

    # rsi = &A[(i+1)*m + i]
    lea    1(%rax), %rsi
    imul   %r12, %rsi
    add    %rax, %rsi
    shl    $3, %rsi
    add    %r14, %rsi

    # rdi = &B[(i+1), 0]
    lea    (%rdx, %r9), %rdi

    .Lk:
        vmovsd (%rsi), %xmm1
        vbroadcastsd %xmm1, %ymm1

        # Vector part: chunks of 4 doubles
        mov    %r13, %rbx
        sub    %r10, %rbx
        shr    $2, %rbx       # rbx = (n - n_tail) / 4
        mov    %rdx, %r11     # r11 = &B[i,0]

        .Lk_vec:
            test   %rbx, %rbx
            jle    .Lk_tail
            vmovupd (%rdi), %ymm3
            vmulpd  %ymm1, %ymm3, %ymm3
            vmovupd (%r11), %ymm2
            vaddpd  %ymm2, %ymm3, %ymm2
            vmovupd %ymm2, (%r11)
            add    $32, %rdi
            add    $32, %r11
            dec    %rbx
            jmp    .Lk_vec

        # Tail part: scalar elements
        .Lk_tail:
            mov    %r10, %rbx
            test   %rbx, %rbx
            jle    .Lk_next
            .Lk_tail_loop:
                vmovsd (%rdi), %xmm3
                vmulsd %xmm1, %xmm3, %xmm3
                vmovsd (%r11), %xmm2
                vaddsd %xmm2, %xmm3, %xmm2
                vmovsd %xmm2, (%r11)
                add    $8, %rdi
                add    $8, %r11
                dec    %rbx
                jne    .Lk_tail_loop

        .Lk_next:
            add    %r8, %rsi
            add    %r9, %rdi
            dec    %rcx
            jg     .Lk

    # Scale row i by alpha
    .Lscale:
        mov    %r13, %rbx
        sub    %r10, %rbx
        shr    $2, %rbx
        mov    %rdx, %r11

        .Lscale_vec:
            test   %rbx, %rbx
            jle    .Lscale_tail
            vmovupd (%r11), %ymm2
            vmulpd  %ymm15, %ymm2, %ymm2
            vmovupd %ymm2, (%r11)
            add    $32, %r11
            dec    %rbx
            jmp    .Lscale_vec

        .Lscale_tail:
            mov    %r10, %rbx
            test   %rbx, %rbx
            jle    .Lnext_i
            .Lscale_tail_loop:
                vmovsd (%r11), %xmm2
                vmulsd %xmm15, %xmm2, %xmm2
                vmovsd %xmm2, (%r11)
                add    $8, %r11
                dec    %rbx
                jne    .Lscale_tail_loop

        .Lnext_i:
            inc    %rax
            add    %r9, %rdx
            cmp    %r12, %rax
            jb     .Li

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.section .note.GNU-stack,"",@progbits
