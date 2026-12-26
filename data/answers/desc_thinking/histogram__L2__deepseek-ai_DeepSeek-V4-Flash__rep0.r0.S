    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Preserve callee-saved registers
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # Arguments:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Zero hist array
    xor     eax, eax
    mov     r8, rdx
    lea     r9, [rcx + r8*8]
.Lzero_loop:
    cmp     rcx, r9
    jae     .Lzero_done
    mov     [rcx], rax
    add     rcx, 8
    jmp     .Lzero_loop
.Lzero_done:

    # Set up pointers
    mov     r10, rsi                # data pointer
    mov     r11, rdi                # n
    # rcx now points to hist again (we moved it), so reset it
    mov     rcx, rdx                # NB: we lost hist pointer! Need to save it earlier.

    # Actually, we must keep hist pointer safe — save it in a callee-saved register.
    # Let's redo: we shouldn't modify rcx before we save it.
    # Better: use another register for the loop.

    # I'll redo from scratch for clarity:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # Save hist pointer in rbx
    mov     rbx, rcx

    # Zero hist
    xor     eax, eax
    mov     r8, rdx
    lea     r9, [rbx + r8*8]
.Lzero_loop:
    cmp     rbx, r9
    jae     .Lzero_done
    mov     [rbx], rax
    add     rbx, 8
    jmp     .Lzero_loop
.Lzero_done:
    # rbx now points to end of hist, but we need start. So reset:
    mov     rbx, rcx                # start of hist

    # Now do histogram:
    mov     r10, rsi                # data
    mov     r11, rdi                # n
    mov     r12, rdx                # nbins (not needed except bounds, but we trust input)

    xor     r13, r13                # i
    mov     r14, r11
    and     r14, -4                 # n rounded down to multiple of 4

.Lvector_loop:
    cmp     r13, r14
    jge     .Lvector_done

    vmovdqu ymm0, [r10 + r13*8]
    vpextrq rax, ymm0, 0
    incq    (%rbx, rax, 8)
    vpextrq rax, ymm0, 1
    incq    (%rbx, rax, 8)
    vpextrq rax, ymm0, 2
    incq    (%rbx, rax, 8)
    vpextrq rax, ymm0, 3
    incq    (%rbx, rax, 8)

    add     r13, 4
    jmp     .Lvector_loop
.Lvector_done:

    # Scalar tail
    mov     r15, r11
    sub     r15, r14                # remaining

.Lscalar_loop:
    test    r15, r15
    jz      .Ldone
    mov     rax, [r10 + r13*8]
    incq    (%rbx, rax, 8)
    inc     r13
    dec     r15
    jmp     .Lscalar_loop

.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
    .size histogram, .-histogram
