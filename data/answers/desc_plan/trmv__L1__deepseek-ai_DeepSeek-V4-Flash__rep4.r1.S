# trmv: void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64: n=RDI, L=RSI, x=RDX, y=RCX
# Uses AVX2 for vectorized inner loops, scalar for tails
# Preserves callee-saved registers

    .globl trmv
    .text

trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # maintain 16-byte alignment

    # Store arguments in callee-saved registers
    movq    %rdi, %r12             # r12 = n
    movq    %rsi, %r13             # r13 = L (base)
    movq    %rdx, %r14             # r14 = x (base)
    movq    %rcx, %r15             # r15 = y (base)

    # Compute row stride in bytes: n * 8
    leaq    (, %rdi, 8), %rbx      # rbx = n*8

    # Outer loop: i = 0 .. n-1
    xorl    %r8d, %r8d             # r8 = i = 0

.Louter_loop:
    cmpq    %r12, %r8
    jge     .Ldone

    # Compute row pointer for L[i][0] = L + i*n*8
    movq    %r13, %rax             # rax = L
    imulq   %rbx, %r8              # r8 = i * n * 8  (temporarily clobbers i)
    addq    %r8, %rax              # rax = L + i*n*8
    movq    %r8, %r10              # r10 = i*n*8 (save for y index)
    movq    %r12, %r8              # restore r8 = n (need to fix: we need i back)
    
    # Actually, let's keep i in a separate register. Use r9 for column index.
    # Fix: save original i before clobbering
    # We'll re-derive: i = (r8 * 8) / n*8, but simpler: keep i in a different way
    
    # Let me redo this properly. Use r11 for i.
    movq    %r8, %r11              # r11 = i (save)
    
    # Compute row pointer properly
    movq    %r13, %rax             # rax = L
    imulq   %rbx, %r11             # r11 = i*n*8
    addq    %r11, %rax             # rax = L + i*n*8 (row base)
    
    # We need the byte offset for y: i*8
    movq    %r8, %rcx              # rcx = i (restore for y indexing)
    
    # Clear accumulator (YMM0) for this row
    vxorpd  %ymm0, %ymm0, %ymm0

    # Inner loop: j = 0 .. i
    xorl    %r9d, %r9d             # r9 = j = 0
    movq    %r8, %rdi              # rdi = i (loop bound)
    incq    %rdi                   # rdi = i+1 (number of elements in row)

.Linner_vec:
    # Check if j + 4 <= i+1  =>  j+3 <= i
    leaq    3(%r9), %rdx           # rdx = j+3
    cmpq    %r8, %rdx              # compare with i
    jg      .Linner_tail

    # Load 4 doubles from L and x
    vmovupd (%rax, %r9, 8), %ymm1
    vmovupd (%r14, %r9, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    addq    $4, %r9
    jmp     .Linner_vec

.Linner_tail:
    # Handle remaining (i+1 - j) elements scalar
    movq    %r9, %rdx              # rdx = j (start of tail)
.Ltail_loop:
    cmpq    %r8, %rdx              # while j <= i
    jg      .Lstore_result

    # Scalar multiply-add using XMM registers
    movsd   (%rax, %rdx, 8), %xmm1
    mulsd   (%r14, %rdx, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .Ltail_loop

.Lstore_result:
    # Horizontal reduction of YMM0: sum of 4 doubles -> scalar
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = low+high (2 doubles)
    vpermilpd $1, %xmm0, %xmm1       # xmm1 = high double
    vaddsd  %xmm1, %xmm0, %xmm0      # scalar sum in xmm0[0]

    # Store to y[i]
    movsd   %xmm0, (%r15, %r8, 8)

    # Next i
    incq    %r8
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    # Restore callee-saved registers
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
