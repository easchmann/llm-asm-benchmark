    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments:
    #   rdi = n (long)
    #   rsi = L (const double*)
    #   rdx = x (const double*)
    #   rcx = y (double*)

    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14              # preserve r14 as we will use it

    mov     %rdi, %rbx        # n
    mov     %rsi, %r12        # L
    mov     %rdx, %r13        # x
    mov     %rcx, %r14        # y

    # Zero y[0..n-1]
    xor     %eax, %eax
    mov     %rbx, %rcx
    xor     %edx, %edx
.Lzero_loop:
    movsd   %xmm0, (%r14,%rdx,8)
    inc     %rdx
    dec     %rcx
    jnz     .Lzero_loop

    # Main row loop: i = 0..n-1
    xor     %r8, %r8          # i = 0

.Lrow_loop:
    # Row offset = i*n
    mov     %r8, %rax
    imul    %rbx, %rax
    lea     (%r12,%rax,8), %r10   # L_row = L + i*n*8

    # j = 0, sum = 0
    xor     %r9, %r9
    xorpd   %xmm0, %xmm0

    # limit = i+1 (columns to process)
    lea     1(%r8), %rcx
    sub     %r9, %rcx          # remaining = i+1 - j

    # Process 4 at a time with AVX2 if at least 4 remain
    cmp     $4, %rcx
    jl      .Lscalar_loop

.Lvec_loop:
    vmovupd (%r10,%r9,8), %ymm1
    vmovupd (%r13,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    add     $4, %r9
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .Lvec_loop

.Lscalar_loop:
    test    %rcx, %rcx
    jle     .Lrow_done
    movsd   (%r10,%r9,8), %xmm1
    mulsd   (%r13,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r9
    dec     %rcx
    jmp     .Lscalar_loop

.Lrow_done:
    # Store result in y[i]
    movsd   %xmm0, (%r14,%r8,8)
    inc     %r8
    cmp     %rbx, %r8
    jl      .Lrow_loop

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size trmv, .-trmv
