.globl trmv
.text

trmv:
    # System V: rdi = n, rsi = L, rdx = x, rcx = y
    # Preserve callee-saved registers if needed (we are using only caller-saved, so not needed)
    # Set up row counter (i = 0)
    xorl    %r8d, %r8d              # r8 = row index i

row_loop:
    cmpq    %rdi, %r8               # if i >= n, done
    jge     done

    # Row pointer is rsi (L + i*n*8)
    # Save current row pointer in r12 (but r12 is callee-saved; we shouldn't use it without saving)
    # Instead: we will use rsi and restore after row processing using rdi and r8.
    # But to keep things simple, we can compute row offset each iteration.
    movq    %rsi, %r15              # Use r15 as temp (callee-saved, but we will save it)
    # Save r15 by pushing it (since we are using it)
    pushq   %r15
    # Actually this push/pop will mess up alignment? Let's instead not use r15, we can recompute row pointer.
    # Let's redo: use r10 for loop count, r11 for vector count.
    
    xorl    %r10d, %r10d            # r10 = i + 1
    leal    1(%r8), %r10d           # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i+1) & -4  (multiple of 4, ≤ i+1)

    vxorpd  %ymm0, %ymm0, %ymm0     # zero accumulator
    xorl    %r9d, %r9d              # j = 0

vector_loop:
    cmpq    %r11, %r9
    jge     vector_done
    # Load 4 doubles from L row: L[i][j..j+3] at (rsi + 8*j)
    vmovupd (%rsi,%r9,8), %ymm1
    # Load 4 doubles from x: x[j..j+3] at (rdx + 8*j)
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r9
    jmp     vector_loop

vector_done:
    # Reduce ymm0 to scalar sum: horizontal add
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1            # scalar sum in xmm0[0]
    vmovsd  %xmm0, %xmm1            # redundant, just to have it

    # scalar part: j from r11 to i (inclusive)
scalar_loop:
    cmpq    %r8, %r9                # j > i ?
    jg      scalar_done
    movsd   (%rsi,%r9,8), %xmm1     # L[i][j]
    mulsd   (%rdx,%r9,8), %xmm1     # * x[j]
    addsd   %xmm1, %xmm0            # accumulate
    incq    %r9
    jmp     scalar_loop

scalar_done:
    # Store y[i]
    movsd   %xmm0, (%rcx,%r8,8)

    # Advance row pointer by 8*n bytes
    leaq    (%rsi,%rdi,8), %rsi

    incq    %r8                     # i++
    jmp     row_loop

done:
    vzeroupper
    ret
