    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   stack: 8(%rsp) = y

    push    %rbp
    mov     %rsp, %rbp
    push    %rdi                    # save nrows on stack

    # Load y from stack
    mov     16(%rbp), %r10          # y pointer

    # Prepare outer loop
    xor     %r11d, %r11d            # i = 0
    test    %rdi, %rdi
    jz      .Ldone

.Louter:
    # Load rowptr[i] and rowptr[i+1]
    mov     (%rdx, %r11, 8), %rax   # start = rowptr[i]
    mov     8(%rdx, %r11, 8), %rsi  # end = rowptr[i+1]

    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0

    # Inner loop
    cmp     %rsi, %rax
    jge     .Lstore

.Linner:
    mov     (%rcx, %rax, 8), %rdi   # col[k]
    movsd   (%r8, %rax, 8), %xmm1   # val[k]
    movsd   (%r9, %rdi, 8), %xmm2   # x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rax
    cmp     %rsi, %rax
    jl      .Linner

.Lstore:
    movsd   %xmm0, (%r10, %r11, 8)

    inc     %r11
    mov     -8(%rbp), %rdi          # reload original nrows
    cmp     %rdi, %r11
    jl      .Louter

.Ldone:
    pop     %rdi
    pop     %rbp
    ret

    .size   spmv, .-spmv
