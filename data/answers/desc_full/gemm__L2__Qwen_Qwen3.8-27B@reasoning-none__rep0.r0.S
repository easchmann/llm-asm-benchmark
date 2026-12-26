    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %rbx      # rbx = ni
    movq    %rsi, %r12      # r12 = nj
    movq    %rdx, %r13      # r13 = nk
    movq    %rcx, %r10      # r10 = C
    movq    %r8,  %r11      # r11 = A (we'll be careful)
    movq    %r9,  %rcx      # rcx = B (temporarily)
    
    # Wait, r9 is B, let me save it properly.
    # Let me redo: 
    # r8 = A, r9 = B. I'll save B to r14 temporarily? No, r14 is i.
    # Let me just use the original registers r8 and r9 for A and B since they're caller-saved 
    # and I'm being careful not to clobber them until I'm done.

    movaps  %xmm0, 64(%rsp) # alpha
    movaps  %xmm1, 72(%rsp) # beta

    xorq    %r14, %r14      # i = 0

.Louter:
    cmpq    %rbx, %r14
    jge     .Ldone

    xorq    %r15, %r15      # j = 0

.Linner:
    cmpq    %r12, %r15
    jge     .Lnext_i

    # dot = 0
    xorps   %xmm3, %xmm3

    xorq    %r11, %r11      # k = 0

    .Lkloop:
        # A[i*nk + k]
        movq    %r13, %rax
        imulq   %r14, %rax
        addq    %r11, %rax
        movq    %r8, %rdx
        addq    %rax, %rdx
        movsd   (%rdx), %xmm4

        # B[k*nj + j]
        movq    %r12, %rax
        imulq   %r11, %rax
        addq    %r15, %rax
        movq    %r9, %rdx
        addq    %rax, %rdx
        movsd   (%rdx), %xmm5

        mulsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm3

        incq    %r11
        cmpq    %r13, %r11
        jl      .Lkloop

    # C[i*nj + j] = alpha * dot + beta * C[i*nj + j]
    movq    %r12, %rax
    imulq   %r14, %rax
    addq    %r15, %rax
    movq    %r10, %rdx
    addq    %rax, %rdx

    movsd   (%rdx), %xmm4
    mulsd   72(%rsp), %xmm4
    mulsd   64(%rsp), %xmm3
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rdx)

    incq    %r15
    jmp     .Linner

.Lnext_i:
    incq    %r14
    jmp     .Louter

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
