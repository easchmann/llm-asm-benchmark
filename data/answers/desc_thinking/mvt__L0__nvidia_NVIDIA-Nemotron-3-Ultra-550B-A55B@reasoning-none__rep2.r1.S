# mvt.S - Matrix Vector Transpose multiplication
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Uses AVX2 instructions for vectorization

.section .text
.balign 32
.globl mvt
.type mvt, @function

mvt:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Register assignment (preserve args):
    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # x1
    movq    %rdx, %r13        # x2
    movq    %rcx, %r12        # y_1
    movq    %r8,  %rbx        # y_2
    movq    %r9,  %r11        # A (base pointer, kept constant)
    
    testq   %r15, %r15
    jle     .L_done
    
    # ============================================================
    # First loop nest: x1[i] += sum_j A[i*n + j] * y_1[j]
    # A is accessed row-major, y_1 is accessed sequentially
    # ============================================================
    
    xorq    %rax, %rax        # i = 0
.L_outer1:
    # Load x1[i] into ymm0 (broadcast to all 4 lanes)
    vmovsd  (%r14,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # Row pointer: A + i*n*8
    imulq   %r15, %rax, %r10  # %r10 = i * n
    leaq    (%r11,%r10,8), %r10   # %r10 = A + i*n*8 = &A[i*n]
    
    movq    %r12, %r9         # y_1 pointer (in %r9)
    xorq    %rcx, %rcx        # j = 0
    
    # Vectorized inner loop (4 doubles per iteration)
    movq    %r15, %r8
    shrq    $2, %r8           # n/4
    testq   %r8, %r8
    je      .L_scalar1
    
.L_vec1:
    # Load 4 elements from A row
    vmovupd (%r10,%rcx,8), %ymm1
    # Load 4 elements from y_1
    vmovupd (%r9,%rcx,8), %ymm2
    # Multiply
    vmulpd  %ymm2, %ymm1, %ymm1
    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $4, %rcx
    decq    %r8
    jne     .L_vec1
    
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Scalar remainder
    movq    %r15, %r8
    andq    $3, %r8
    testq   %r8, %r8
    je      .L_store1
    
.L_scalar1:
    # Process remaining 1-3 elements
    cmpq    %r15, %rcx
    jge     .L_store1
    
.L_scalar_loop1:
    vmovsd  (%r10,%rcx,8), %xmm1
    vmulsd  (%r9,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .L_scalar_loop1
    
.L_store1:
    vmovsd  %xmm0, (%r14,%rax,8)
    
    incq    %rax
    cmpq    %r15, %rax
    jl      .L_outer1
    
    # ============================================================
    # Second loop nest: x2[i] += sum_j A[j*n + i] * y_2[j]
    # A is accessed column-major (strided), y_2 is accessed sequentially
    # ============================================================
    
    xorq    %rax, %rax        # i = 0
.L_outer2:
    # Load x2[i] into ymm0
    vmovsd  (%r13,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # Column base: A + i*8 (since A[j*n + i] = A + (j*n + i)*8)
    leaq    (%r11,%rax,8), %r10   # %r10 = A + i*8
    
    movq    %rbx, %r9         # y_2 pointer
    xorq    %rcx, %rcx        # j = 0
    
    # Scalar loop for column access (strided loads not efficient to vectorize without gather)
    .L_scalar_loop2:
    # Address of A[j*n + i] = A + (j*n + i)*8 = %r10 + j*n*8
    movq    %rcx, %rdx
    imulq   %r15, %rdx        # %rdx = j * n
    vmovsd  (%r11,%rdx,8), %xmm1  # A[j*n + i]  (since %r11=base, %r10=%r11+i*8, but %r11+%rdx*8 = A+j*n*8, need +i*8)
    # Correction: A[j*n + i] = A + (j*n + i)*8 = %r11 + (%rdx + %rax)*8
    # %rdx = j*n, %rax = i, so:
    addq    %rax, %rdx        # %rdx = j*n + i
    vmovsd  (%r11,%rdx,8), %xmm1  # A[j*n + i]
    vmulsd  (%r9,%rcx,8), %xmm1, %xmm1  # * y_2[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .L_scalar_loop2
    
    # Horizontal sum of ymm0 (only low lane has value, but do it anyway)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    vmovsd  %xmm0, (%r13,%rax,8)
    
    incq    %rax
    cmpq    %r15, %rax
    jl      .L_outer2
    
.L_done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
