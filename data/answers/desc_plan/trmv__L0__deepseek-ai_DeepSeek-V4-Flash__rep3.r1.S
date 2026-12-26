    .text
    .globl trmv

# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64 calling convention:
#   rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Move n to a safe register
    movq    %rdi, %r14                # r14 = n

    # Special case n == 1
    cmpq    $1, %r14
    jne     .Ln_not_one
    movsd   (%rsi), %xmm0             # L[0]
    mulsd   (%rdx), %xmm0             # L[0] * x[0]
    movsd   %xmm0, (%rcx)             # y[0] = result
    jmp     .Ldone

.Ln_not_one:
    # Initialize outer loop
    xorq    %r12, %r12                # i = 0

.Louter_loop:
    cmpq    %r14, %r12
    jge     .Ldone                    # if i >= n, done

    # Compute row_start = L + i * n
    movq    %r12, %rax                # rax = i
    imulq   %r14, %rax                # rax = i * n
    leaq    (%rsi, %rax, 8), %r8      # r8 = L + i*n*8 (byte offset)

    # Zero y[i]
    movq    %r12, %rax
    leaq    (%rcx, %rax, 8), %r10     # r10 = &y[i]
    movq    $0, (%r10)

    # Initialize inner loop
    xorq    %rbx, %rbx                # j = 0

    # Vector accumulator (4 doubles) in ymm0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Check if we have at least 4 elements to process
    movq    %r12, %rax                # rax = i
    subq    $3, %rax                  # rax = i - 3
    cmpq    %rbx, %rax
    jl      .Lvector_done             # if i-3 < j, no vector loop

.Lvector_loop:
    # Load 4 doubles from L row (r8 + j*8)
    vmovupd (%r8, %rbx, 8), %ymm1
    # Load 4 doubles from x (rdx + j*8)
    vmovupd (%rdx, %rbx, 8), %ymm2

    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # Increment j by 4
    addq    $4, %rbx

    # Check if j <= i-3 (i.e., j+3 <= i)
    movq    %r12, %rax
    subq    $3, %rax                   # rax = i-3
    cmpq    %rax, %rbx
    jle     .Lvector_loop

.Lvector_done:
    # Horizontal sum of ymm0 (4 lanes) into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Store sum to y[i] (scalar part)
    movsd   %xmm0, (%r10)

    # Scalar tail: process remaining j
    cmpq    %r12, %rbx
    jg      .Louter_next              # if j > i, go to next i

.Lscalar_tail:
    # Load L[i*n+j], multiply by x[j], add to y[i]
    movsd   (%r8, %rbx, 8), %xmm1     # L[i*n+j]
    mulsd   (%rdx, %rbx, 8), %xmm1    # L[i*n+j] * x[j]
    addsd   %xmm1, %xmm0              # accumulate in xmm0
    movsd   %xmm0, (%r10)             # store to y[i]

    # Increment j
    incq    %rbx
    cmpq    %r12, %rbx
    jle     .Lscalar_tail

.Louter_next:
    # Increment i
    incq    %r12
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
