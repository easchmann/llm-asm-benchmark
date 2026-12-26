    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12

    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha

    # Move m and n into usable registers
    movq    %rdi, %r9          # r9 = i (row index)
    xorl    %r9d, %r9d         # i = 0

    # r12 = n & -4  (number of vector elements, multiples of 4)
    movq    %rsi, %r12
    andq    $-4, %r12          # for 4-wide vectorize

    # Broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    # Prepare for scaling by alpha (vector) later

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # r8 = B + 8*n*i  (row i start)
    movq    %rcx, %r8
    imulq   %rsi, %r9
    leaq    (%rcx, %r9, 8), %r8
    # restore r9 to i (we clobbered it with n*i, so recompute)
    xorl    %r9d, %r9d
    movq    %rdi, %r9          # but we lost original i; use another reg? 
    # Recompute i: we had i in r9, now destroyed. Better use r9 as i and handle addressing directly.
    # Let's start again with clean registers.

    # Actually, we'll set i=0 in r9 at top and increment at end.
    # So redo:

    .Lrow_loop_clean:
    cmpq    %rdi, %r9
    jge     .Ldone

    # compute row i pointer: B + (long)i * n * 8
    movq    %rsi, %rax
    imulq   %r9, %rax          # rax = i*n
    leaq    (%rcx, %rax, 8), %r8   # r8 = B + 8*i*n

    # k = i+1
    leaq    1(%r9), %r11       # r11 = k

    # If k >= m, skip the inner loop
    cmpq    %rdi, %r11
    jge     .Lscale_row

.Lk_loop:
    # load A[k*m + i]
    movq    %rdi, %rax
    imulq   %r11, %rax         # rax = k*m
    addq    %r9, %rax          # rax = k*m + i
    vmovsd  (%rdx, %rax, 8), %xmm2   # load scalar A[k][i]
    vbroadcastsd %xmm2, %ymm2

    # pointer to B row k: B + 8*n*k
    movq    %rsi, %rax
    imulq   %r11, %rax         # rax = n*k
    leaq    (%rcx, %rax, 8), %r10    # r10 = &B[k][0]

    # vector part: j = 0 .. r12 step 4
    xorl    %ebx, %ebx         # j = 0

    cmpq    %r12, %rbx
    jge     .Lscalar_tail

.Lvector_loop:
    # load B[i][j:j+3]
    vmovupd (%r8, %rbx, 8), %ymm3
    # load B[k][j:j+3]
    vmovupd (%r10, %rbx, 8), %ymm4
    # B[i][j] += A[k][i] * B[k][j]
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)

    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lvector_loop

.Lscalar_tail:
    # scalar remainder: j = r12 to n-1
    cmpq    %rsi, %rbx
    jge     .Lnext_k
.Lscalar_loop:
    # B[i][j] += A[k][i] * B[k][j]
    vmovsd  (%r8, %rbx, 8), %xmm3
    vmovsd  (%r10, %rbx, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rbx, 8)

    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscalar_loop

.Lnext_k:
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    # scale row i by alpha
    # vector part
    xorl    %ebx, %ebx
    cmpq    %r12, %rbx
    jge     .Lscale_tail
.Lscale_vec:
    vmovupd (%r8, %rbx, 8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lscale_vec

.Lscale_tail:
    cmpq    %rsi, %rbx
    jge     .Lrow_done
.Lscale_scalar:
    vmovsd  (%r8, %rbx, 8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rbx, 8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscale_scalar

.Lrow_done:
    # next i
    incq    %r9
    jmp     .Lrow_loop_clean

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
