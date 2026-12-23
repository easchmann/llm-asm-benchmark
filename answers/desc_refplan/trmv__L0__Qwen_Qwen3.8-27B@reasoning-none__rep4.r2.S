.text
.globl trmv

# void trmv(long n, const double *L, const double *x, double *y)
# System V x86-64: rdi=n, rsi=L, rdx=x, rcx=y

trmv:
    # Save caller-saved registers we will clobber
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rbx

    movq    %rdi, %r10          # r10 = n
    # rsi = L (current row pointer, will advance)
    # rdx = x
    # rcx = y

    testq   %r10, %r10
    je      .Ltrmv_done

    xorl    %ebx, %ebx          # ebx = i = 0

.Ltrmv_outer:
    # i = rbx
    # Number of elements in this row: i + 1
    leal    1(%ebx), %r9d       # r9 = i + 1 (count)

    # Vector part: process up to (i+1) & ~3 elements
    movl    %r9d, %r11d
    andl    $0xFFFFFFFC, %r11d  # r11 = (i+1) & ~3

    # Accumulator
    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = 0

    movl    $0, %r8d            # r8 = j = 0

    # Vector part
    testl   %r11d, %r11d
    je      .Ltrmv_scalar

.Ltrmv_vec:
    # Load 4 doubles from L's current row, at offset r8*8
    # rsi points to the start of the current row
    vmovupd (%rsi, %r8, 8), %ymm1
    # Load 4 doubles from x at offset r8*8
    vmovupd (%rdx, %r8, 8), %ymm2
    # Multiply
    vmulpd  %ymm2, %ymm1, %ymm1
    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0
    # Advance j by 4
    addl    $4, %r8d
    # Check if j < r11
    cmpl    %r11d, %r8d
    jl      .Ltrmv_vec

    # Reduce ymm0 to scalar sum
    # ymm0 contains [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd    %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s2, s1+s3]
    # Now we need to sum the two doubles in xmm0
    # Use shufpd to swap: shufpd $0x1, %xmm0, %xmm0 -> [s1+s3, s1+s3]
    # Better: just use addsd with the upper half moved to lower
    # Use: 
    #   movhlps %xmm0, %xmm1  -> xmm1 = [s1+s3, s1+s3] (upper 64 bits copied to lower)
    #   Wait, movhlps: dst[63:0] = src[127:64], dst[127:64] = src[127:64]
    # Actually movhlps src, dst: dst[63:0] = src[127:64], dst[127:64] unchanged
    # So: movhlps %xmm0, %xmm1: xmm1[63:0] = xmm0[127:64] = s1+s3
    # Then: addsd %xmm1, %xmm0: xmm0[63:0] = (s0+s2) + (s1+s3)
    movhlps   %xmm0, %xmm1
    addsd     %xmm1, %xmm0
    # Now xmm0[63:0] contains the sum of all 4 vector lanes

.Ltrmv_scalar:
    # Scalar part: while j <= i (i.e., j < i+1)
    # r8 = current j (already at r11 after vector part)
    # r9 = i + 1 (the bound)
    # Load current scalar sum into xmm0 (already done if we came from vector, 
    #   but if r11 was 0, xmm0 is 0 from vxorpd above)
    
    # We need to add L[row + j] * x[j] for j from r8 to i
    # L[row + j] = *(rsi + 8*j)
    # x[j] = *(rdx + 8*j)
    
    cmpq    %r9, %r8
    jge     .Ltrmv_store

.Ltrmv_scalar_loop:
    vmulsd  (%rdx, %r8, 8), (%rsi, %r8, 8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $1, %r8
    cmpq    %r9, %r8
    jl      .Ltrmv_scalar_loop

.Ltrmv_store:
    # Store result to y[i]
    movsd   %xmm0, (%rcx, %rbx, 8)
    
    # Advance to next row
    # rsi += 8 * n
    leaq    8(, %r10, 8), %rsi
    # Actually, that's not right. We need rsi = rsi + 8*n
    # Let me redo:
    # We need to advance rsi by 8 * n bytes
    # But we overwrote rsi... wait no, we didn't. Let me check.
    # Actually, I need to be careful. Let me recompute.
    # The row pointer should advance by 8*n each iteration.
    
    # But wait, I used rsi as the row pointer and modified it in the store.
    # Let me restructure: I should save the row pointer separately or compute offset.
    
    # Actually, let me just use a separate register for the row base.
    # I'll restart with a cleaner approach.

    popq    %rbx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
.Ltrmv_done:
    vzeroupper
    ret
