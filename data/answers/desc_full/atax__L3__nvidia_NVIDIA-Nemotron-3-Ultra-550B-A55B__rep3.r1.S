.section .text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

atax:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve arguments in callee-saved registers
    movq    %rdi, %rbx        # m
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r14        # x
    movq    %r8,  %r15        # y
    # r9 = tmp (keep in r9)

    # Precompute constants
    movq    %r12, %r8         # n
    salq    $3, %r8           # r8 = n * 8 (row stride in bytes)
    movq    %r12, %rdx
    andq    $-4, %rdx         # rdx = n_vec = n & ~3 (multiple of 4)

    # ------------------------------------------------------------
    # Phase 1: tmp = A * x
    # ------------------------------------------------------------
    movq    %r13, %r11        # row_ptr = A
    xorq    %r10, %r10        # i = 0

.Louter1:
    cmpq    %rbx, %r10
    jge     .Lend_outer1

    # Vector accumulator (4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax        # j = 0

    # Vectorized inner loop: process 4 doubles per iteration
    cmpq    %rdx, %rax
    jge     .Lreduce1

.Lvec1:
    vmovupd (%r14, %rax, 8), %ymm1      # load x[j:j+3]
    vmovupd (%r11, %rax, 8), %ymm2      # load A[i, j:j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0     # acc += A * x
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Lvec1

.Lreduce1:
    # Reduce ymm0 (4 lanes) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits (lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0         # add lanes 2,3 to 0,1
    vhaddpd %xmm0, %xmm0, %xmm0         # horizontal add: [0+1, 0+1]
    # xmm0[0] now holds sum of 4 lanes

    # Scalar remainder loop
    cmpq    %r12, %rax
    jge     .Lstore_tmp

.Lscalar1:
    movsd   (%r11, %rax, 8), %xmm1
    mulsd   (%r14, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lscalar1

.Lstore_tmp:
    movsd   %xmm0, (%r9, %r10, 8)       # tmp[i] = sum

    # Next row
    addq    %r8, %r11
    incq    %r10
    jmp     .Louter1

.Lend_outer1:

    # ------------------------------------------------------------
    # Phase 2: y = A^T * tmp
    # ------------------------------------------------------------

    # Initialize y to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    cmpq    %rdx, %rax
    jge     .Lzero_scalar

.Lzero_vec:
    vmovupd %ymm0, (%r15, %rax, 8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Lzero_vec

.Lzero_scalar:
    cmpq    %r12, %rax
    jge     .Lzero_done
    movq    $0, (%r15, %rax, 8)
    incq    %rax
    jmp     .Lzero_scalar

.Lzero_done:

    # Outer loop over rows
    xorq    %r10, %r10        # i = 0
    movq    %r13, %r11        # row_ptr = A

.Louter2:
    cmpq    %rbx, %r10
    jge     .Lend_outer2

    # Broadcast tmp[i] to ymm3
    vmovsd  (%r9, %r10, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Inner loop over columns
    xorq    %rax, %rax
    cmpq    %rdx, %rax
    jge     .Lacc_scalar

.Lacc_vec:
    vmovupd (%r15, %rax, 8), %ymm0      # load y[j:j+3]
    vmovupd (%r11, %rax, 8), %ymm1      # load A[i, j:j+3]
    vfmadd231pd %ymm3, %ymm1, %ymm0     # y += tmp[i] * A
    vmovupd %ymm0, (%r15, %rax, 8)      # store y
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Lacc_vec

.Lacc_scalar:
    cmpq    %r12, %rax
    jge     .Lnext_row

.Lscalar_acc:
    movsd   (%r15, %rax, 8), %xmm0
    movsd   (%r11, %rax, 8), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15, %rax, 8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lscalar_acc

.Lnext_row:
    addq    %r8, %r11
    incq    %r10
    jmp     .Louter2

.Lend_outer2:

    # Clean up AVX/SSE transition
    vzeroupper

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size atax, .-atax
