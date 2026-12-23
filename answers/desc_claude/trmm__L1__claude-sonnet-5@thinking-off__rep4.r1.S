.globl trmm
.text
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r8
    movq    %rsi, %r9
    movq    %rdx, %r10
    movq    %rcx, %r11

    vbroadcastsd %xmm0, %ymm1
    vmovapd %xmm0, %xmm2

    xorq    %rax, %rax
    movq    %r8, %r12
    imulq   $8, %r12
    movq    %r9, %r13
    imulq   $8, %r13

.row_loop:
    cmpq    %r8, %rax
    jge     .done

    movq    %rax, %rbx
    imulq   %r13, %rbx
    addq    %r11, %rbx

    movq    %rax, %rcx
    incq    %rcx

.k_loop:
    cmpq    %r8, %rcx
    jge     .scale_row

    movq    %rcx, %rdx
    imulq   %r12, %rdx
    addq    %r10, %rdx
    movq    %rax, %rsi
    imulq   $8, %rsi
    addq    %rsi, %rdx
    vmovsd  (%rdx), %xmm3
    vbroadcastsd %xmm3, %ymm3

    movq    %rcx, %rdx
    imulq   %r13, %rdx
    addq    %r11, %rdx

    xorq    %rsi, %rsi

.col_loop4:
    movq    %r9, %rdi
    subq    %rsi, %rdi
    cmpq    $4, %rdi
    jl      .col_loop1

    vmovupd (%rbx,%rsi,8), %ymm4
    vmovupd (%rdx,%rsi,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rsi,8)

    addq    $4, %rsi
    jmp     .col_loop4

.col_loop1:
    cmpq    %r9, %rsi
    jge     .next_k

    vmovsd  (%rbx,%rsi,8), %xmm4
    vmovsd  (%rdx,%rsi,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rsi,8)

    incq    %rsi
    jmp     .col_loop1

.next_k:
    incq    %rcx
    jmp     .k_loop

.scale_row:
    xorq    %rsi, %rsi

.scale_loop4:
    movq    %r9, %rdi
    subq    %rsi, %rdi
    cmpq    $4, %rdi
    jl      .scale_loop1

    vmovupd (%rbx,%rsi,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rsi,8)

    addq    $4, %rsi
    jmp     .scale_loop4

.scale_loop1:
    cmpq    %r9, %rsi
    jge     .next_row

    vmovsd  (%rbx,%rsi,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rsi,8)

    incq    %rsi
    jmp     .scale_loop1

.next_row:
    incq    %rax
    jmp     .row_loop

.done:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
