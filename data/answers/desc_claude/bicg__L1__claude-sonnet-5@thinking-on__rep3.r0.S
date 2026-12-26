# bicg: void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# SysV AMD64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r (at entry)
#
# Algorithm:
#   s[0..m-1] = 0
#   for i in 0..n-1:
#       q[i] = sum_j A[i*m+j] * p[j]
#       for j in 0..m-1:
#           s[j] += r[i] * A[i*m+j]

    .globl bicg
    .text
bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r11        # r11 = m
    movq %rsi, %r12        # r12 = n
    movq %rdx, %r13        # r13 = row pointer into A (advances each row)
    # rcx = s (fixed base), r8 = q (fixed base), r9 = p (fixed base)
    movq 56(%rsp), %r14    # r14 = r pointer (7th arg, from stack; 48 bytes pushed + 8 ret addr)

    movq %r11, %rbx
    andq $-4, %rbx          # rbx = m rounded down to multiple of 4 (vector bound)

    # ---- zero s[0..m-1] ----
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax
zloop:
    cmpq %rbx, %rax
    jge zrem
    vmovupd %ymm0, (%rcx,%rax,8)
    addq $4, %rax
    jmp zloop
zrem:
    cmpq %r11, %rax
    jge zdone
    movq $0, (%rcx,%rax,8)
    incq %rax
    jmp zrem
zdone:

    # ---- main row loop ----
    xorq %r15, %r15         # i = 0
row_loop:
    cmpq %r12, %r15
    jge row_done

    vbroadcastsd (%r14,%r15,8), %ymm1   # ymm1 = r[i] in all lanes
    vxorpd %ymm2, %ymm2, %ymm2           # ymm2 = dot-product accumulator

    xorq %rax, %rax         # j = 0
col_loop:
    cmpq %rbx, %rax
    jge col_hsum
    vmovupd (%r13,%rax,8), %ymm3        # A chunk
    vmovupd (%r9,%rax,8), %ymm4         # p chunk
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2           # sum += A*p

    vmovupd (%rcx,%rax,8), %ymm6        # s chunk
    vmulpd %ymm1, %ymm3, %ymm7           # r_i * A
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)

    addq $4, %rax
    jmp col_loop

col_hsum:
    vextractf128 $1, %ymm2, %xmm8
    vaddpd %xmm8, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2          # xmm2 low = full dot-product sum

col_rem:
    cmpq %r11, %rax
    jge col_done
    movsd (%r13,%rax,8), %xmm3
    movsd (%r9,%rax,8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2                   # sum += A*p

    movsd (%rcx,%rax,8), %xmm6
    movsd (%r14,%r15,8), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, (%rcx,%rax,8)

    incq %rax
    jmp col_rem

col_done:
    movsd %xmm2, (%r8,%r15,8)            # q[i] = sum

    leaq (%r13,%r11,8), %r13             # advance row pointer by m elements
    incq %r15
    jmp row_loop

row_done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
