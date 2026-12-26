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
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Save alpha and beta to memory (since we need to use xmm registers)
    # Use a small stack area
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)        # alpha
    movsd   %xmm1, 8(%rsp)       # beta

    # Save arguments to callee-saved registers
    movq    %rdi, %r14           # r14 = n
    movq    %rsi, %r15           # r15 = m
    movq    %r8, %r12            # r12 = C pointer
    movq    %r9, %r13            # r13 = A pointer

    # Outer loop: i from 0 to n-1
    xorq    %rax, %rax           # i = 0

.Louter_loop:
    cmpq    %r14, %rax
    jge     .Louter_loop_end

    # Compute pointers for row i
    # Ai = A + i * m * 8 bytes
    movq    %rax, %rcx
    imulq   %r15, %rcx           # rcx = i * m
    shlq    $3, %rcx             # rcx = i * m * 8
    addq    %r13, %rcx           # rcx = Ai

    # Ci = C + i * n * 8 bytes
    movq    %rax, %rdx
    imulq   %r14, %rdx           # rdx = i * n
    shlq    $3, %rdx             # rdx = i * n * 8
    addq    %r12, %rdx           # rdx = Ci

    # Inner loop: j from 0 to i
    xorq    %rsi, %rsi           # j = 0

.Linner_loop:
    cmpq    %rax, %rsi
    jg      .Linner_loop_end

    # Compute Aj = A + j * m * 8 bytes
    movq    %rsi, %r8
    imulq   %r15, %r8            # r8 = j * m
    shlq    $3, %r8              # r8 = j * m * 8
    addq    %r13, %r8            # r8 = Aj

    # Compute dot product of Ai (%rcx) and Aj (%r8) over m elements
    # Using scalar loop for simplicity and correctness
    # We'll accumulate in %xmm0
    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0

    movq    %r15, %r11           # r11 = m (remaining count)
    leaq    (%rcx), %r10         # r10 = current pointer in Ai
    leaq    (%r8), %rbx          # rbx = current pointer in Aj

.Ldot_loop:
    testq   %r11, %r11
    je      .Ldot_sum

    movsd   (%r10), %xmm1        # load Ai element
    movsd   (%rbx), %xmm2        # load Aj element
    mulsd   %xmm2, %xmm1         # multiply
    addsd   %xmm1, %xmm0         # accumulate

    addq    $8, %r10
    addq    $8, %rbx
    decq    %r11
    jmp     .Ldot_loop

.Ldot_sum:
    # xmm0 = dot product
    # Now: C[i][j] = alpha * dot + beta * C[i][j]
    # Ci[j] is at %rdx + j * 8

    movq    %rsi, %r11
    shlq    $3, %r11             # r11 = j * 8
    addq    %rdx, %r11           # r11 = &C[i][j]

    movsd   (%rsp), %xmm1        # alpha
    movsd   8(%rsp), %xmm2       # beta

    movsd   (%r11), %xmm3        # C[i][j]
    mulsd   %xmm2, %xmm3         # beta * C[i][j]

    movsd   %xmm0, %xmm4         # dot product
    mulsd   %xmm1, %xmm4         # alpha * dot

    addsd   %xmm3, %xmm4         # alpha * dot + beta * C[i][j]
    movsd   %xmm4, (%r11)        # store result

    incq    %rsi                 # j++
    jmp     .Linner_loop

.Linner_loop_end:
    incq    %rax                 # i++
    jmp     .Louter_loop

.Louter_loop_end:
    # Epilogue
    addq    $16, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
