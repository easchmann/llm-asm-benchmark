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
    subq    $32, %rsp        # room for alpha, beta

    movq    %rdi, %r13      # r13 = ni
    movq    %rsi, %r12      # r12 = nj
    movq    %rdx, %rbx      # rbx = nk
    movsd   %xmm0, 16(%rsp) # alpha
    movsd   %xmm1, 24(%rsp) # beta
    movq    %r9,  %r14      # r14 = C
    movq    %r10, %r15      # r15 = A
    movq    %r11, %r11      # r11 = B (keep in r11)

    xorq    %r14, %r14      # NO, r14 is C. I need a loop counter.
    
    # Let me use r14 for i-loop counter, and save C elsewhere.
    # Ugh. Let me use:
    # r13 = ni
    # r12 = nj
    # rbx = nk
    # r14 = C pointer
    # r15 = A pointer
    # r11 = B pointer
    # Loop vars: rax (i), rdi (j), rsi (k) -- these are caller-saved, fine.
    
    # Actually let me just use scratch regs freely since I've saved all callee-saved ones.
    
    movq    %r9,  %r14      # r14 = C
    movq    %r10, %r15      # r15 = A
    # r11 = B already
    
    xorq    %rax, %rax      # i = 0
.Louter:
    cmpq    %r13, %rax
    jge     .Ldone
    xorq    %rdi, %rdi      # j = 0
.Linner:
    cmpq    %r12, %rdi
    jge     .Lnext_i
    xorps   %xmm3, %xmm3    # dot = 0
    xorq    %rsi, %rsi      # k = 0
.Lkloop:
    # A[i*nk + k]
    movq    %rbx, %rcx
    imulq   %rax, %rcx
    addq    %rsi, %rcx
    addq    %r15, %rcx
    movsd   (%rcx), %xmm4

    # B[k*nj + j]
    movq    %r12, %rcx
    imulq   %rsi, %rcx
    addq    %rdi, %rcx
    addq    %r11, %rcx
    movsd   (%rcx), %xmm5

    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    incq    %rsi
    cmpq    %rbx, %rsi
    jl      .Lkloop

    # C[i*nj + j] = alpha * dot + beta * C[i*nj + j]
    movq    %r12, %rcx
    imulq   %rax, %rcx
    addq    %rdi, %rcx
    addq    %r14, %rcx

    movsd   (%rcx), %xmm4
    mulsd   24(%rsp), %xmm4     # beta * C
    mulsd   16(%rsp), %xmm3     # alpha * dot
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rcx)

    incq    %rdi
    jmp     .Linner

.Lnext_i:
    incq    %rax
    jmp     .Louter

.Ldone:
    addq    $32, %rsp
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
