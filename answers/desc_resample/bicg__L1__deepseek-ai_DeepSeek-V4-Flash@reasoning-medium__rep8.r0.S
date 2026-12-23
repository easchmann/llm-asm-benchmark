.text
.globl bicg
.type bicg, @function
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee‑saved registers
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # s
    movq %r8, %rbx           # q
    # p stays in %r9 (caller‑saved, safe to keep)
    # r is at 16(%rbp)

    # Zero out s[0..m-1]
    vxorps %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx          # j = 0
    movq %r12, %rax
    andq $-4, %rax           # m_floor = m & ~3
    jz .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r15,%rcx,8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jb  .Lzero_vec
.Lzero_tail:
    cmpq %r12, %rcx
    jge .Lzero_done
.Lzero_scalar:
    movsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    cmpq %r12, %rcx
    jb  .Lzero_scalar
.Lzero_done:

    # Main row loop (i from 0 to n-1)
    xorl %r8d, %r8d          # i = 0
.Lrow_loop:
    cmpq %r13, %r8
    jae .Lrow_done

    # row_ptr = A + i * m   (each element is 8 bytes)
    movq %r8, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r10

    # Load r[i] and broadcast to YMM1
    movq 16(%rbp), %rdx      # r base pointer
    movsd (%rdx,%r8,8), %xmm15
    vbroadcastsd %xmm15, %ymm1

    # ymm0 will accumulate the dot product for q[i]
    vxorps %ymm0, %ymm0, %ymm0

    # Process columns in chunks of 4 (AVX2)
    xorl %ecx, %ecx          # j = 0
    movq %r12, %r11
    andq $-4, %r11           # m_floor
    testq %r11, %r11
    jz  .Lrow_tail

.Lrow_vec_loop:
    vmovupd (%r10,%rcx,8), %ymm2   # A[i][j..j+3]
    vmovupd (%r9,%rcx,8),  %ymm3   # p[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm4    # a*p
    vaddpd  %ymm4, %ymm0, %ymm0    # dot accumulator += a*p

    vmulpd  %ymm1, %ymm2, %ymm4    # r[i] * a
    vmovupd (%r15,%rcx,8), %ymm5   # s[j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5    # s[j] += r[i]*a
    vmovupd %ymm5, (%r15,%rcx,8)

    addq $4, %rcx
    cmpq %r11, %rcx
    jb   .Lrow_vec_loop

.Lrow_tail:
    cmpq %r12, %rcx
    jge  .Lrow_store_q

.Lrow_tail_loop:
    vmovsd (%r10,%rcx,8), %xmm2    # a
    vmovsd (%r9,%rcx,8),  %xmm3    # p
    # dot accumulation (scalar)
    vmovsd %xmm2, %xmm4
    vmulsd %xmm3, %xmm4, %xmm4     # a*p
    vaddsd %xmm4, %xmm0, %xmm0     # dot += a*p

    # s update (scalar)
    vmulsd %xmm15, %xmm2, %xmm5    # r[i]*a
    vmovsd (%r15,%rcx,8), %xmm6    # s[j]
    vaddsd %xmm5, %xmm6, %xmm6     # s[j] += r[i]*a
    vmovsd %xmm6, (%r15,%rcx,8)

    incq %rcx
    cmpq %r12, %rcx
    jb   .Lrow_tail_loop

.Lrow_store_q:
    # Horizontal sum of ymm0 to a single scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # sum low+high halves
    vhaddpd %xmm0, %xmm0, %xmm0    # sum the two remaining doubles
    vmovsd %xmm0, (%rbx,%r8,8)     # q[i] = result

    incq %r8
    jmp  .Lrow_loop

.Lrow_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size bicg, .-bicg
