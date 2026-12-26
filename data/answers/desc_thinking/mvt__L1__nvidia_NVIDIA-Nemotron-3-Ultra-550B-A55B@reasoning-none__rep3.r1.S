.globl mvt
.section .text

mvt:
    # Arguments (System V AMD64 ABI):
    # RDI = n (long)
    # RSI = x1 (double *)
    # RDX = x2 (double *)
    # RCX = y_1 (const double *)
    # R8  = y_2 (const double *)
    # R9  = A  (const double *)

    # Save callee-saved registers used inside the function
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13          # n
    movq    %rsi, %r14          # x1
    movq    %rdx, %r15          # x2
    movq    %rcx, %r12          # y_1
    # y_2 is in R8
    # A is in R9

    testq   %r13, %r13
    jle     .Lexit              # n <= 0 (should not happen per spec, but safe)

    movq    %r13, %rbp          # save n for outer loop limits
    xorl    %eax, %eax          # i = 0

.Louter1:
    # Loop 1: x1[i] += sum_j A[i][j] * y_1[j]
    # Row i starts at A + i * n * 8
    movq    %rax, %rsi
    imulq   %r13, %rsi          # rsi = i * n
    leaq    (%r9,%rsi,8), %rsi  # rsi = &A[i*n]

    # rdi = &y_1[0]
    movq    %r12, %rdi
    # rdx = &x1[i]
    leaq    (%r14,%rax,8), %rdx
    # Load x1[i]
    vmovsd  (%rdx), %xmm0       # acc = x1[i]

    xorl    %ecx, %ecx          # j = 0
    cmpq    $4, %r13
    jl      .Lscalar1_loop

.Lvec1_loop:
    # Vectorized: 4 doubles per iteration (AVX2 / 256-bit)
    vmovupd (%rsi,%rcx,8), %ymm1       # A[i][j..j+3]
    vmovupd (%rdi,%rcx,8), %ymm2       # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1        # A * y_1
    # Horizontal sum of 4 elements in ymm1
    vhaddpd %ymm1, %ymm1, %ymm1        # [a0+a1, a2+a3, b0+b1, b2+b3]
    vperm2f128 $0x1, %ymm1, %ymm1, %ymm3 # swap 128-bit lanes -> [b0+b1, b2+b3, a0+a1, a2+a3]
    vaddpd  %ymm3, %ymm1, %ymm1        # [a0+a1+b0+b1, a2+a3+b2+b3, ...]
    vhaddpd %ymm1, %ymm1, %ymm1        # [sum, sum, sum, sum]
    vmovsd  %xmm1, %xmm3               # extract low 64 bits (sum)
    vaddsd  %xmm3, %xmm0, %xmm0        # accumulate

    addq    $4, %rcx
    cmpq    %r13, %rcx
    jl      .Lvec1_loop

.Lscalar1_loop:
    cmpq    %r13, %rcx
    jge     .Lstore1
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdi,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar1_loop

.Lstore1:
    vmovsd  %xmm0, (%rdx)

    incq    %rax
    cmpq    %rbp, %rax
    jl      .Louter1

    # Loop 2: x2[i] += sum_j A[j][i] * y_2[j]
    # Column access with stride n*8. Use AVX2 vgatherdpd.
    
    # Precompute stride = n * 8 in rbx (callee-saved, already pushed)
    movq    %r13, %rbx
    salq    $3, %rbx                # %rbx = n * 8 (stride in bytes)

    # Build index vector for vgatherdpd: [0, stride, 2*stride, 3*stride]
    # Store on stack and load to %ymm4
    subq    $32, %rsp
    movq    $0, (%rsp)
    movq    %rbx, 8(%rsp)
    leaq    (%rbx,%rbx), %rax
    movq    %rax, 16(%rsp)
    leaq    (%rax,%rbx), %rax
    movq    %rax, 24(%rsp)
    vmovupd (%rsp), %ymm4           # %ymm4 = indices
    addq    $32, %rsp

    xorl    %eax, %eax              # i = 0

.Louter2:
    # rdx = &x2[i]
    leaq    (%r15,%rax,8), %rdx
    vmovsd  (%rdx), %xmm0           # acc = x2[i]

    # rsi = base = &A[i] (column i, row 0)
    leaq    (%r9,%rax,8), %rsi
    # rdi = &y_2[0]
    movq    %r8, %rdi

    xorl    %ecx, %ecx              # j = 0
    cmpq    $4, %r13
    jl      .Lscalar2_loop

.Lvec2_loop:
    # Gather 4 elements from column i: A[j*n + i] for j = rcx..rcx+3
    # Addresses = base (rsi) + indices (ymm4) where indices are j * stride.
    # But vgatherdpd uses base + index*scale. Our indices in ymm4 are [0, stride, 2*stride, 3*stride].
    # We need indices for current j: [j*stride, (j+1)*stride, ...].
    # Since vgatherdpd indices are qwords, we can add j*stride to the index vector.
    # However, vgatherdpd does not support adding a base offset to indices directly.
    # Standard pattern: base = A + i*8. Indices = [0, n*8, 2n*8, 3n*8] * 1 (scale=1).
    # But this only works for j=0. For next iteration j=4, we need indices [4*n*8, 5*n*8, ...].
    # We can update the index vector by adding 4*stride to each element.
    # Or, simpler: set base = A + i*8. Indices = j * n * 8.
    # We can compute indices on the fly in a register and broadcast? No.
    # Better: Keep base = A. Indices = (i + j*n)*8. But i changes per outer loop.
    # Let's use base = A. Indices = i*8 + j*n*8.
    # Since i is constant in inner loop, we can add i*8 to base register.
    # Base = A + i*8 (which is rsi).
    # Indices = j * n * 8.
    # For j=0, indices = [0, n*8, 2n*8, 3n*8].
    # For j=4, indices = [4*n*8, 5*n*8, 6*n*8, 7*n*8] = prev + 4*n*8.
    # We can maintain the index vector in ymm4 and add 4*stride each iteration.
    # 4*stride = 4 * n * 8 = 32 * n.
    # We have stride in rbx. 4*stride = rbx * 4.
    # We can do vpaddq with a constant vector.
    
    # Setup for first iteration: ymm4 = [0, stride, 2*stride, 3*stride] (already loaded)
    # We need a ymm register with [4*stride, 4*stride, 4*stride, 4*stride] for increment.
    # Compute 4*stride in rax.
    movq    %rbx, %rax
    salq    $2, %rax                # rax = 4 * stride
    vmovq   %rax, %xmm5
    vpbroadcastq %xmm5, %ymm5       # ymm5 = [4*stride, 4*stride, 4*stride, 4*stride]

.Lvec2_loop_body:
    vgatherdpd (%rsi), %ymm4, %ymm1  # load 4 doubles from A column
    vmovupd  (%rdi,%rcx,8), %ymm2    # load y_2[j..j+3]
    vmulpd   %ymm2, %ymm1, %ymm1     # multiply
    # Horizontal sum
    vhaddpd  %ymm1, %ymm1, %ymm1
    vperm2f128 $0x1, %ymm1, %ymm1, %ymm3
    vaddpd   %ymm3, %ymm1, %ymm1
    vhaddpd  %ymm1, %ymm1, %ymm1
    vmovsd   %xmm1, %xmm3
    vaddsd   %xmm3, %xmm0, %xmm0

    addq     $4, %rcx
    cmpq     %r13, %rcx
    jge      .Lvec2_done

    # Increment indices for next 4 elements
    vpaddq   %ymm5, %ymm4, %ymm4
    jmp      .Lvec2_loop_body

.Lvec2_done:
    # Remainder loop for j
    jmp      .Lscalar2_remainder_check

.Lscalar2_remainder:
    # Scalar: A[j*n + i] = rsi + j * stride
    # rsi = A + i*8. stride = rbx.
    # Address = rsi + rcx * rbx
    imulq    %rbx, %rcx, %rax        # offset = j * stride
    vmovsd   (%rsi,%rax), %xmm1
    vmulsd   (%rdi,%rcx,8), %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    incq     %rcx
    cmpq     %r13, %rcx
    jl       .Lscalar2_remainder

.Lscalar2_remainder_check:
    cmpq     %r13, %rcx
    jl       .Lscalar2_remainder

.Lstore2:
    vmovsd   %xmm0, (%rdx)

    incq     %rax
    cmpq     %rbp, %rax
    jl       .Louter2

    jmp      .Lexit

# Scalar fallback for Loop 2 (if n < 4)
.Lscalar2_loop:
    # This label is jumped to from .Louter2 if n < 4.
    # But .Louter2 is the vectorized outer loop. We need a separate scalar outer loop.
    # The structure above enters .Louter2 only if n >= 4? No, .Louter2 runs for all i.
    # The check `cmpq $4, %r13; jl .Lscalar2_loop` is inside .Louter2.
    # If n < 4, it jumps to .Lscalar2_loop which must handle the inner loop for current i,
    # then continue outer loop.
    # Let's fix the scalar path for Loop 2.
    # We are inside .Louter2, i in rax, rdx, rsi, rdi set up.
    # rcx=0.
    # Fall through to scalar inner loop.
    jmp      .Lscalar2_inner

.Lscalar2_inner:
    # A[j*n + i] = rsi + j * n * 8. n in r13.
    imulq    %r13, %rcx, %rax        # j * n
    leaq     (%rsi,%rax,8), %rax     # address
    vmovsd   (%rax), %xmm1
    vmulsd   (%rdi,%rcx,8), %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    incq     %rcx
    cmpq     %rbp, %rcx              # compare j with n (rbp holds n)
    jl       .Lscalar2_inner

    vmovsd   %xmm0, (%rdx)

    incq     %rax                    # i++
    cmpq     %rbp, %rax
    jl       .Louter2                # continue outer loop (will take scalar branch again)

    jmp      .Lexit

.Lexit:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
