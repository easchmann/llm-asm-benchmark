    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments: rdi = n, rsi = L, rdx = x, rcx = y
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # align stack to 16 bytes

    mov     %rdi, %r15        # r15 = n
    mov     %rsi, %r12        # r12 = L (base pointer)
    mov     %rdx, %r13        # r13 = x
    mov     %rcx, %r14        # r14 = y

    xor     %rbx, %rbx        # i = 0 (row index)

.Lrow_loop:
    cmp     %r15, %rbx
    jge     .Ldone

    # Compute row offset: i * n * 8 bytes
    mov     %rbx, %rax
    imul    %r15, %rax
    shl     $3, %rax          # bytes offset for row start
    lea     (%r12,%rax), %r8  # r8 = &L[i][0]

    # Initialize sum accumulator
    xorpd   %xmm0, %xmm0      # sum = 0.0 (double)

    xor     %rcx, %rcx        # j = 0 (column index)

.Linner_loop:
    cmp     %rbx, %rcx
    jg      .Lstore_y

    # Load L[i][j] and x[j], multiply and accumulate
    movsd   (%r8,%rcx,8), %xmm1   # L[i][j]
    movsd   (%r13,%rcx,8), %xmm2   # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rcx
    jmp     .Linner_loop

.Lstore_y:
    movsd   %xmm0, (%r14,%rbx,8)   # y[i] = sum

    inc     %rbx
    jmp     .Lrow_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size trmv, .-trmv
