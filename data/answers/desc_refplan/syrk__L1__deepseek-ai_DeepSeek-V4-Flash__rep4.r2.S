.globl syrk
.text

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
syrk:
    pushq %rbx               # callee-saved
    movq %rsi, %rbx          # m
    andq $-4, %rbx           # rbx = (m & ~3), vector iterations

    movq %rcx, %r8           # r8 = row i of A
    movq %rdx, %r9           # r9 = row i of C

    xorq %rdx, %rdx          # i = 0
.L_row_loop:
    cmpq %rdi, %rdx
    jge .L_done

    movq %r8, %r10           # r10 = row j of A (start at row i)
    xorq %r11, %r11          # j = 0
.L_col_loop:
    cmpq %rdx, %r11          # j <= i
    jg .L_next_row

    # compute dot product of A[i][*] and A[j][*]
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator = 0
    vxorpd %ymm3, %ymm3, %ymm3   # temporary accumulator for reduction
    xorq %rax, %rax              # k = 0
    cmpq %rbx, %rax
    jge .L_scalar_tail

.L_vec_loop:
    vmovupd (%r8,%rax,8), %ymm4
    vmovupd (%r10,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rbx, %rax
    jl .L_vec_loop

    # reduce vector accumulator to scalar manually
    vextractf128 $1, %ymm2, %xmm3   # high half
    vaddpd %xmm2, %xmm3, %xmm2      # sum high + low (2 doubles)
    vmovddup %xmm2, %xmm3           # duplicate low double
    vaddpd %xmm2, %xmm3, %xmm2      # add low + high double
    vmovsd %xmm2, %xmm2, %xmm2      # ensure only low double is kept

.L_scalar_tail:
    # scalar tail (k from rbx to m)
    movq %rbx, %rax
    cmpq %rsi, %rax
    jge .L_finish_dot

.L_tail_loop:
    movsd (%r8,%rax,8), %xmm4
    movsd (%r10,%rax,8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    incq %rax
    cmpq %rsi, %rax
    jl .L_tail_loop

.L_finish_dot:
    # C[i][j] = beta * C[i][j] + alpha * d
    movsd (%r9,%r11,8), %xmm4   # C[i][j]
    mulsd %xmm1, %xmm4          # beta * C
    mulsd %xmm0, %xmm2          # alpha * d (d is in xmm2)
    addsd %xmm2, %xmm4          # add alpha*d
    movsd %xmm4, (%r9,%r11,8)   # store back

    incq %r11
    addq %rsi, %r10             # advance row j by m doubles
    jmp .L_col_loop

.L_next_row:
    addq $1, %rdx                # i++
    addq %rdi, %r9               # advance C row by n doubles
    addq %rsi, %r8               # advance A row i by m doubles
    jmp .L_row_loop

.L_done:
    vzeroupper
    popq %rbx
    ret
