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
    
    # Register assignment:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A
    
    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # x1
    movq    %rdx, %r13        # x2
    movq    %rcx, %r12        # y_1
    movq    %r8,  %rbx        # y_2
    movq    %r9,  %r11        # A
    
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
    
    # Pointers for this row
    leaq    (%r11,%rax,8), %r10   # A + i*n (but need *n, not *8)
    # Actually: A[i*n + j] where A is double*, so byte offset = (i*n + j)*8
    # %r11 = A, %rax = i, need i*n*8
    imulq   %r15, %rax, %r10      # %r10 = i * n
    leaq    (%r11,%r10,8), %r10   # %r10 = A + i*n*8 = &A[i*n]
    
    movq    %r12, %r9             # y_1 pointer
    xorq    %rcx, %rcx            # j = 0
    
    # Vectorized inner loop (4 doubles per iteration)
    movq    %r15, %r8
    shrq    $2, %r8               # n/4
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
    
    # For column access: A[j*n + i] = A + (j*n + i)*8
    # Base pointer for column i: A + i*8
    leaq    (%r11,%rax,8), %r10   # %r10 = A + i*8
    
    movq    %rbx, %r9             # y_2 pointer
    xorq    %rcx, %rcx            # j = 0
    
    # Vectorized inner loop - process 4 rows at a time
    # We load 4 consecutive y_2 elements and 4 A elements from column i
    # A elements are at stride n*8 bytes
    movq    %r15, %r8
    shrq    $2, %r8               # n/4
    testq   %r8, %r8
    je      .L_scalar2
    
    # Precompute stride = n*8*4 = n*32 for 4-row steps
    imulq   $32, %r15, %r11       # %r11 = n*32 (but we need original A later!)
    # Save original A pointer
    movq    56(%rbp), %r11        # A from stack (6th arg at 8+48=56)
    
.L_vec2:
    # Load 4 y_2 elements
    vmovupd (%r9,%rcx,8), %ymm1
    
    # Load 4 A elements from column i at rows j, j+1, j+2, j+3
    # Addresses: A[(j+0)*n + i], A[(j+1)*n + i], A[(j+2)*n + i], A[(j+3)*n + i]
    # Byte offsets: (j*n + i)*8, ((j+1)*n + i)*8, etc.
    # = j*n*8 + i*8, (j+1)*n*8 + i*8, etc.
    # Base: A + i*8 = %r10
    # Stride between rows: n*8
    
    vmovsd  (%r10,%rcx,8), %xmm2          # j=0: A[j*n + i]
    vmovsd  (%r10,%rcx,8), %xmm3          # placeholder
    # Actually need to load from 4 different rows
    # %r10 = A + i*8, so row j is at %r10 + j*n*8
    
    # Better: use gather or scalar loads
    # Since AVX2 has vgatherdpd, but it's slow. Use scalar loads into ymm.
    
    vmovsd  (%r10,%rcx,8), %xmm2          # row j
    vmovsd  (%r10,%rcx,8), %xmm3          # dummy
    # Actually we need 4 separate loads
    vmovsd  (%r10,%rcx,8), %xmm2          # A[j*n + i]
    leaq    (%r10,%r15,8), %rdx           # A + (j+1)*n*8 + i*8? No.
    # %r15 = n, so n*8 is row stride in bytes
    
    # Let's do it properly with 4 scalar loads
    vmovsd  (%r10,%rcx,8), %xmm2          # j
    vmovsd  8(%r10,%rcx,8), %xmm3         # This is wrong - need row stride
    
    # Correct approach:
    # %r10 = A + i*8 (column base)
    # Row stride = n*8 bytes
    # Element at row j+k: %r10 + (j+k)*n*8
    
    vmovsd  (%r10,%rcx,8), %xmm2          # j*0 + 0? No: %rcx is j index
    # Wait: %rcx = j*4? No, %rcx increments by 4
    # At iteration k, %rcx = 4*k
    # Row j = 4*k + m for m=0,1,2,3
    # Address = %r10 + (4*k + m)*n*8
    
    # This is too complex for vectorization. Use scalar loop for second nest.
    # Jump to scalar version.
    jmp     .L_scalar2
    
    # Vectorized version abandoned - use scalar for column access
    # (AVX2 gather is slow, scalar with prefetch is better)
    
.L_scalar2:
    # Scalar loop for second nest
    xorq    %rcx, %rcx            # j = 0
.L_scalar_loop2:
    vmovsd  (%r10,%rcx,8), %xmm1  # This is WRONG - %r10 is A+i*8, need row stride
    # Correct: A[j*n + i] = *(A + j*n*8 + i*8)
    # %r11 = A, %rax = i, %rcx = j
    # Address = %r11 + %rcx*%r15*8 + %rax*8
    # But %r15 = n, so row stride = n*8
    
    # Recompute address each time:
    movq    %rcx, %rdx
    imulq   %r15, %rdx            # j * n
    addq    %rax, %rdx            # j*n + i
    vmovsd  (%r11,%rdx,8), %xmm1  # A[j*n + i]
    vmulsd  (%r9,%rcx,8), %xmm1, %xmm1  # * y_2[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .L_scalar_loop2
    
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
