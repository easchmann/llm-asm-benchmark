.text
.globl trmm
.type trmm, @function
.size trmm, .-trmm

trmm:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12         # r12 = m
    mov    %rsi, %r13         # r13 = n
    mov    %rdx, %r14         # r14 = A base
    mov    %rcx, %r15         # r15 = B base
    movsd  %xmm0, %xmm15      # xmm15 = alpha
    vbroadcastsd %xmm15, %ymm15

    # Row strides in bytes
    mov    %r12, %r8
    shl    $3, %r8            # r8 = 8*m
    mov    %r13, %r9
    shl    $3, %r9            # r9 = 8*n

    # n_vec and n_tail
    mov    %r13, %rbx
    and    $3, %rbx           # rbx = n % 4
    mov    %r13, %r11
    sub    %rbx, %r11        # r11 = n_vec = n - (n%4)

    xor    %eax, %eax          # i = 0
.Li:
    # rdx = &B[i*n]
    mov    %rax, %rdx
    imul   %r13, %rdx
    shl    $3, %rdx
    add    %r15, %rdx

    # rcx = m - 1 - i (number of k values)
    mov    %r12, %rcx
    sub    %rax, %rcx
    dec    %rcx

    test   %rcx, %rcx
    jle    .Lscale

    # rsi = &A[(i+1)*m + i]  (first element below diagonal in column i)
    lea    1(%rax), %rsi
    imul   %r12, %rsi
    add    %rax, %rsi
    shl    $3, %rsi
    add    %r14, %rsi

    # rdi = &B[(i+1)*n]
    lea    1(%rax), %rdi
    imul   %r13, %rdi
    shl    $3, %rdi
    add    %r15, %rdi

    # k-loop: for k = i+1 .. m-1
    .Lk:
        vmovsd %xmm1, (%rsi)
        vbroadcastsd %xmm1, %ymm1    # ymm1 = A[k,i] in all lanes

        # Vector part: n_vec elements in groups of 4
        mov    %r11, %r10            # r10 = remaining vector elements
        xor    %r11d, %r11d          # r11 = byte offset within row
        .Lk_vec:
            test   %r10, %r10
            jle    .Lk_tail
            vmovupd %ymm2, (%rdi, %r11)
            vmulpd  %ymm2, %ymm1, %ymm2
            vaddpd  %ymm2, (%rdx, %r11), %ymm2
            vmovupd %ymm2, (%rdx, %r11)
            add    $32, %r11
            sub    $4, %r10
            jmp    .Lk_vec

        # Tail part: rbx remaining scalar elements
        .Lk_tail:
            mov    %rbx, %r10
            .Lk_tail_loop:
                test   %r10, %r10
                jle    .Lk_next
                vmovsd %xmm2, (%rdi, %r11)
                vmulsd %xmm2, %xmm1, %xmm2
                vaddsd %xmm2, (%rdx, %r11), %xmm2
                vmovsd %xmm2, (%rdx, %r11)
                add    $8, %r11
                dec    %r10
                jmp    .Lk_tail_loop

        .Lk_next:
            add    %r8, %rsi
            add    %r9, %rdi
            dec    %rcx
            jg     .Lk

    # Scale row i by alpha
    .Lscale:
        mov    %r13, %r11
        sub    %rbx, %r11            # r11 = n_vec (recomputed)

        mov    %r11, %r10
        xor    %r11d, %r11d
        .Lscale_vec:
            test   %r10, %r10
            jle    .Lscale_tail
            vmulpd %ymm15, (%rdx, %r11), %ymm1
            vmovupd %ymm1, (%rdx, %r11)
            add    $32, %r11
            sub    $4, %r10
            jmp    .Lscale_vec

        .Lscale_tail:
            mov    %rbx, %r10
            .Lscale_tail_loop:
                test   %r10, %r10
                jle    .Lnext_i
                vmulsd %xmm15, (%rdx, %r11), %xmm1
                vmovsd %xmm1, (%rdx, %r11)
                add    $8, %r11
                dec    %r10
                jmp    .Lscale_tail_loop

        .Lnext_i:
            inc    %rax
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
