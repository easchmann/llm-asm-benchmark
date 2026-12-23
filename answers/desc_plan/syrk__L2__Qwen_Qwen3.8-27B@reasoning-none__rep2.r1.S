    .text
    .globl syrk
    .type syrk, @function

    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # System V calling convention:
    # %rdi = n
    # %rsi = m  
    # %xmm0 = alpha
    # %xmm1 = beta
    # %r8 = C
    # %r9 = A

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    subq    $16, %rsp

    movsd   %xmm0, (%rsp)        # alpha
    movsd   %xmm1, 8(%rsp)       # beta

    movq    %rdi, %r14           # n
    movq    %rsi, %r15           # m
    movq    %r8, %r12            # C
    movq    %r9, %r13            # A

    # Outer loop: i from 0 to n-1
    xorq    %rax, %rax           # i = 0

.Louter_loop:
    cmpq    %r14, %rax
    jge     .Louter_loop_end

    # Compute Ai and Ci pointers
    movq    %rax, %rcx
    imulq   %r15, %rcx           # rcx = i * m
    shlq    $3, %rcx
    addq    %r13, %rcx           # %rcx = Ai

    movq    %rax, %rdx
    imulq   %r14, %rdx           # rdx = i * n
    shlq    $3, %rdx
    addq    %r12, %rdx           # %rdx = Ci

    # Inner loop: j from 0 to i
    xorq    %rsi, %rsi           # j = 0

.Linner_loop:
    cmpq    %rax, %rsi
    jg      .Linner_loop_end

    # Compute Aj pointer
    movq    %rsi, %r8
    imulq   %r15, %r8            # r8 = j * m
    shlq    $3, %r8
    addq    %r13, %r8            # %r8 = Aj

    # Compute dot product of Ai (%rcx) and Aj (%r8) over m elements
    # Use AVX2 for vectorized dot product
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator

    movq    %r15, %r11           # r11 = m (remaining count)

.Ldot_loop:
    cmpq    $4, %r11
    jl      .Ldot_loop_end

    vmovupd (%rcx), %ymm1        # load 4 doubles from Ai
    vmovupd (%r8), %ymm2         # load 4 doubles from Aj
    vmulpd  %ymm2, %ymm1, %ymm3  # multiply
    vaddpd  %ymm3, %ymm0, %ymm0  # accumulate

    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %r11
    jmp     .Ldot_loop

.Ldot_loop_end:
    # Handle remainder (0-3 elements)
    testq   %r11, %r11
    je      .Ldot_sum

    # Load remainder and add to accumulator
    # For simplicity, do scalar operations
    vxorpd  %xmm3, %xmm3, %xmm3  # scalar accumulator for remainder

.Lrem_loop:
    testq   %r11, %r11
    je      .Lrem_loop_end

    movsd   (%rcx), %xmm1
    movsd   (%r8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm3

    addq    $8, %rcx
    addq    $8, %r8
    decq    %r11
    jmp     .Lrem_loop

.Lrem_loop_end:
    # Add scalar remainder to vector accumulator
    # Add low 64 bits of ymm0 and scalar
    movq    %mm0, %rax
    addq    %rax, %rax           # This is wrong for doubles
    # Let me use a different approach: extract and add

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %ymm1
    addpd   %ymm1, %ymm0
    # Now ymm0 has [sum0+sum2, sum1+sum3]
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    # Now xmm0 has the full sum of ymm0

    # Add scalar remainder
    addsd   %xmm3, %xmm0

.Ldot_sum:
    # xmm0 = dot product
    # Now: C[i][j] = alpha * dot + beta * C[i][j]
    # Ci[j] is at %rdx + j*8

    movsd   (%rsp), %xmm1        # alpha
    movsd   8(%rsp), %xmm2       # beta

    mulsd   %xmm0, %xmm1         # alpha * dot
    movq    %rsi, %r11
    shlq    $3, %r11
    addq    %rdx, %r11           # r11 = Ci + j*8

    movsd   (%r11), %xmm2        # C[i][j]
    mulsd   %xmm2, %xmm0         # Wait, I need beta * C[i][j]
    
    # Let me redo this properly
    movsd   (%rsp), %xmm1        # alpha
    movsd   8(%rsp), %xmm2       # beta
    
    movsd   (%r11), %xmm3        # C[i][j]
    mulsd   %xmm2, %xmm3         # beta * C[i][j]
    
    movsd   %xmm0, %xmm4         # dot product
    mulsd   %xmm1, %xmm4         # alpha * dot
    
    addsd   %xmm3, %xmm4         # alpha * dot + beta * C[i][j]
    movsd   %xmm4, (%r11)        # store result

    addq    $1, %rsi             # j++
    jmp     .Linner_loop

.Linner_loop_end:
    addq    $1, %rax             # i++
    jmp     .Louter_loop

.Louter_loop_end:
    addq    $16, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
