# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# For each row i (increasing), and each column j:
#   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
#
# Rows k > i are still unmodified when row i is processed, so the
# update is done in place. Columns are processed 4 at a time with AVX
# (vmulpd/vaddpd, no FMA), with a scalar tail. The summation order
# matches the scalar reference (acc = 0, then k ascending).
#
# Register use:
#   r8  = i            r9  = j (column index)
#   r10 = k            r11 = &A[k][i] (walks by m*8 bytes)
#   rax = &B[k][j]     (walks by n*8 bytes)
#   r12 = m*8          r13 = n*8
#   r14 = &B[i][0]     rbx = &B[i+1][0]
#   r15 = &A[i+1][i]   ymm15 = alpha broadcast

        .text
        .globl  trmm
        .type   trmm, @function

trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha (all lanes)
        leaq    (,%rdi,8), %r12         # r12 = m*8
        leaq    (,%rsi,8), %r13         # r13 = n*8

        xorq    %r8, %r8                # i = 0

outer_i:
        cmpq    %rdi, %r8
        jge     done

        # r14 = &B[i][0] = rcx + i*n*8
        movq    %r8, %r14
        imulq   %r13, %r14
        addq    %rcx, %r14
        # rbx = &B[i+1][0]
        leaq    (%r14,%r13), %rbx
        # r15 = &A[i+1][i] = rdx + ((i+1)*m + i)*8
        leaq    1(%r8), %r15
        imulq   %rdi, %r15
        addq    %r8, %r15
        leaq    (%rdx,%r15,8), %r15

        xorq    %r9, %r9                # j = 0

# ---------- vector loop: 4 columns at a time ----------
vec_loop:
        leaq    4(%r9), %rax
        cmpq    %rsi, %rax
        ja      scalar_loop             # if j+4 > n, go to scalar tail

        vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0
        leaq    1(%r8), %r10            # k = i+1
        movq    %r15, %r11              # &A[k][i]
        leaq    (%rbx,%r9,8), %rax      # &B[k][j]

vk_loop:
        cmpq    %rdi, %r10
        jge     vk_done
        vbroadcastsd (%r11), %ymm1      # A[k][i] broadcast
        vmulpd  (%rax), %ymm1, %ymm1    # * B[k][j..j+3]
        vaddpd  %ymm1, %ymm0, %ymm0     # acc += product
        addq    %r12, %r11              # next row of A (k+1)
        addq    %r13, %rax              # next row of B (k+1)
        incq    %r10
        jmp     vk_loop
vk_done:
        leaq    (%r14,%r9,8), %r11      # &B[i][j]
        vaddpd  (%r11), %ymm0, %ymm0    # acc += B[i][j..j+3]
        vmulpd  %ymm15, %ymm0, %ymm0    # * alpha
        vmovupd %ymm0, (%r11)
        addq    $4, %r9
        jmp     vec_loop

# ---------- scalar tail: one column at a time ----------
scalar_loop:
        cmpq    %rsi, %r9
        jae     next_i

        vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0
        leaq    1(%r8), %r10            # k = i+1
        movq    %r15, %r11              # &A[k][i]
        leaq    (%rbx,%r9,8), %rax      # &B[k][j]

sk_loop:
        cmpq    %rdi, %r10
        jge     sk_done
        vmovsd  (%r11), %xmm1           # A[k][i]
        vmulsd  (%rax), %xmm1, %xmm1    # * B[k][j]
        vaddsd  %xmm1, %xmm0, %xmm0     # acc += product
        addq    %r12, %r11
        addq    %r13, %rax
        incq    %r10
        jmp     sk_loop
sk_done:
        leaq    (%r14,%r9,8), %r11      # &B[i][j]
        vaddsd  (%r11), %xmm0, %xmm0    # acc += B[i][j]
        vmulsd  %xmm15, %xmm0, %xmm0    # * alpha
        vmovsd  %xmm0, (%r11)
        incq    %r9
        jmp     scalar_loop

next_i:
        incq    %r8
        jmp     outer_i

done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
