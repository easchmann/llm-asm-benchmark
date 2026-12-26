    .text
    .globl trmm
    .type trmm, @function

trmm:
    mov     r12, rdi         # r12 = m
    mov     r13, rsi         # r13 = n
    mov     r14, rdx         # r14 = A
    mov     r15, rcx         # r15 = B
    movsd   xmm1, xmm0       # xmm1 = alpha
    
    test    r12, r12
    je      .Ldone
    test    r13, r13
    je      .Ldone
    
    mov     rax, r12
    dec     rax              # rax = m-1
    
.Louter:
    # rax = i
    mov     rdx, rax
    imul    rdx, r13
    lea     rdx, [r15 + rdx*8]  # rdx = &B[i]
    
    xor     rcx, rcx
.Lscale:
    cmp     rcx, r13
    jge     .Lscale_end
    movsd   xmm2, [rdx + rcx*8]
    mulsd   xmm2, xmm1
    movsd   [rdx + rcx*8], xmm2
    inc     rcx
    jmp     .Lscale
.Lscale_end:
    
    mov     r8, rax
    inc     r8
.Ljloop:
    cmp     r8, r12
    jge     .Ljloop_end
    
    mov     r9, r8
    imul    r9, r12
    add     r9, rax
    movsd   xmm2, [r14 + r9*8]
    mulsd   xmm2, xmm1
    
    mov     r9, r8
    imul    r9, r13
    lea     r9, [r15 + r9*8]
    
    xor     r10d, r10d
.Lkloop:
    cmp     r10, r13
    jge     .Lkloop_end
    movsd   xmm3, [r9 + r10*8]
    mulsd   xmm3, xmm2
    movsd   xmm4, [rdx + r10*8]
    addsd   xmm4, xmm3
    movsd   [rdx + r10*8], xmm4
    inc     r10
    jmp     .Lkloop
.Lkloop_end:
    
    inc     r8
    jmp     .Ljloop
.Ljloop_end:
    
    dec     rax
    cmp     rax, -1
    jne     .Louter
    
.Ldone:
    ret
    .size trmm, .-trmm
