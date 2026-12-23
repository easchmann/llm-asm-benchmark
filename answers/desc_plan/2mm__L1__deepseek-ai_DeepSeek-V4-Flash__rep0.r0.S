    .text
    .globl mm2
    .type mm2, @function
    
mm2:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save arguments
    movq    %rdi, %rbx          # ni
    movq    %rsi, %r12          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r14          # nl
    movq    %r8,  %r11          # tmp
    movq    %r9,  %r15          # A
    
    # Load stack arguments (after 6 pushes, offsets are +56, +64, +72)
    movq    56(%rsp), %rsi      # B
    movq    64(%rsp), %rbp      # C
    movq    72(%rsp), %r10      # D
    
    # Save alpha and beta in xmm12, xmm13 (callee-saved? Actually xmm8-15 are caller-saved, but we don't call anything)
    vmovapd %xmm0, %xmm12      # alpha
    vmovapd %xmm1, %xmm13      # beta
    
    # ========== STEP 1: tmp = alpha * (A * B) ==========
    xorq    %rdi, %rdi          # i = 0
.L1_outer:
    cmpq    %rbx, %rdi
    jge     .L2_prep
    
    xorq    %r8, %r8            # j = 0
.L1_mid:
    cmpq    %r12, %r8
    jge     .L1_next_i
    
    # acc = 0.0
    vxorpd  %xmm0, %xmm0, %xmm0  # use xmm0 as accumulator
    xorq    %r9, %r9            # k = 0
.L1_inner:
    cmpq    %r13, %r9
    jge     .L1_store
    
    # A[i*nk + k] * B[k*nj + j]
    movq    %rdi, %rax
    imulq   %r13, %rax
    addq    %r9, %rax          # i*nk + k
    movsd   (%r15,%rax,8), %xmm1 # A element
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r8, %rax          # k*nj + j
    movsd   (%rsi,%rax,8), %xmm2 # B element
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    jmp     .L1_inner
    
.L1_store:
    # tmp[i*nj + j] = alpha * acc
    movq    %rdi, %rax
    imulq   %r12, %rax
    addq    %r8, %rax          # i*nj + j
    mulsd   %xmm12, %xmm0      # alpha * acc
    movsd   %xmm0, (%r11,%rax,8)
    
    incq    %r8
    jmp     .L1_mid
    
.L1_next_i:
    incq    %rdi
    jmp     .L1_outer
    
.L2_prep:
    # ========== STEP 2: D = beta * D + tmp * C ==========
    xorq    %rdi, %rdi          # i = 0
.L2_outer:
    cmpq    %rbx, %rdi
    jge     .done
    
    xorq    %r8, %r8            # j = 0
.L2_mid:
    cmpq    %r14, %r8
    jge     .L2_next_i
    
    # acc = 0.0
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9            # k = 0
.L2_inner:
    cmpq    %r12, %r9
    jge     .L2_store
    
    # tmp[i*nj + k] * C[k*nl + j]
    movq    %rdi, %rax
    imulq   %r12, %rax
    addq    %r9, %rax          # i*nj + k
    movsd   (%r11,%rax,8), %xmm1 # tmp element
    movq    %r9, %rax
    imulq   %r14, %rax
    addq    %r8, %rax          # k*nl + j
    movsd   (%rbp,%rax,8), %xmm2 # C element
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    jmp     .L2_inner
    
.L2_store:
    # D[i*nl + j] = beta * D[i*nl + j] + acc
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %r8, %rax          # i*nl + j
    movsd   (%r10,%rax,8), %xmm1 # D element
    mulsd   %xmm13, %xmm1      # beta * D
    addsd   %xmm0, %xmm1       # + acc
    movsd   %xmm1, (%r10,%rax,8)
    
    incq    %r8
    jmp     .L2_mid
    
.L2_next_i:
    incq    %rdi
    jmp     .L2_outer
    
.done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm2, .-mm2
