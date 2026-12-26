    .globl histogram
    .type histogram, @function

histogram:
    push    %rbp
    mov     %rsp, %rbp
    sub     $48, %rsp

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12       # r12 = n
    mov     %rsi, %r13       # r13 = data pointer
    mov     %rcx, %r14       # r14 = hist base

    # Zero hist[0..nbins-1]
    mov     %rdx, %r15       # r15 = nbins
    xorps   %xmm0, %xmm0     # zero xmm0

    # Vector zero with 16-byte (2 long) chunks
    mov     %r15, %rax
    shr     $1, %rax          # rax = nbins / 2
    test    %rax, %rax
    jne     .Lzero_vec

    # Scalar zero for small nbins
.Lzero_scalar:
    test    %r15, %r15
    jle     .Lzero_done
.Lzero_scalar_loop:
    movq    $0, (%r14)
    add     $8, %r14
    dec     %r15
    jne     .Lzero_scalar_loop
    jmp     .Lzero_done

.Lzero_vec:
.Lzero_vec_loop:
    movdqu  %xmm0, (%r14)
    add     $16, %r14
    dec     %rax
    jne     .Lzero_vec_loop

    # Handle odd remainder
    mov     %r15, %rax
    test    %rax, %rax
    jle     .Lzero_done
    # Wait, r15 was nbins, but we used rax = nbins/2 for vec loop
    # Need to check: if nbins was odd, we have 1 remaining
    mov     %rdx, %rax       # reload nbins
    test    $1, %rax
    jle     .Lzero_done
    movq    $0, (%r14)

.Lzero_done:
    # Histogram loop
    test    %r12, %r12
    jle     .Lepilogue

.Lhist_loop:
    mov     (%r13), %rbx
    lea     (%r14, %rbx, 8), %rax
    lock
    addq    $1, (%rax)
    add     $8, %r13
    dec     %r12
    jne     .Lhist_loop

.Lepilogue:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    leave
    ret

    .size histogram, .-histogram
