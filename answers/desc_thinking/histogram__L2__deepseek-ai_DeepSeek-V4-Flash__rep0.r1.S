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

    # Save hist pointer in rbx
    mov     rbx, rcx

    # Zero hist array
    xor     eax, eax
    mov     r8, rdx
    lea     r9, [rbx + r8*8]
.Lzero_loop:
    cmp     rbx, r9
    jae     .Lzero_done
    mov     QWORD PTR [rbx], rax
    add     rbx, 8
    jmp     .Lzero_loop
.Lzero_done:

    # Restore hist pointer
    mov     rbx, rcx

    # Set up pointers and loop variables
    mov     r10, rsi                # data pointer
    mov     r11, rdi                # n
    mov     r12, rdx                # nbins (unused but keep)

    # Process data in chunks of 4 using AVX2
    xor     r13, r13                # i = 0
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
    sub     r15, r14                # remaining elements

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
