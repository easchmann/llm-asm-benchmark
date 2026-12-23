    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols (not used in this simple traversal)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   stack: 8(%rsp) = y (since first arg is at 0(%rsp) after return address)

    push    %rbp
    mov     %rsp, %rbp

    # Load y from stack
    mov     16(%rbp), %r10          # y pointer

    # Prepare for outer loop
    xor     %r11d, %r11d            # i = 0
    test    %rdi, %rdi
    jz      .Ldone

.Louter:
    # Load rowptr[i] and rowptr[i+1]
    mov     (%rdx, %r11, 8), %rax   # start = rowptr[i]
    mov     8(%rdx, %r11, 8), %rbx  # end = rowptr[i+1]

    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0

    # Inner loop
    cmp     %rbx, %rax
    jge     .Lstore                 # if start >= end, skip inner loop

.Linner:
    # Load col[k] (long) and val[k] (double)
    mov     (%rcx, %rax, 8), %r12   # col[k]
    movsd   (%r8, %rax, 8), %xmm1   # val[k]

    # Load x[col[k]]
    movsd   (%r9, %r12, 8), %xmm2

    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rax
    cmp     %rbx, %rax
    jl      .Linner

.Lstore:
    # Store y[i] = sum
    movsd   %xmm0, (%r10, %r11, 8)

    inc     %r11
    cmp     %rdi, %r11
    jl      .Louter

.Ldone:
    pop     %rbp
    ret

    .size   spmv, .-spmv
