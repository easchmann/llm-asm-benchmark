.text
.globl bicg
bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r=8(%rsp)
    movq 8(%rsp), %r10          # r10 = r pointer

    # ---- Clear s (vector + scalar) ----
    movq %rdi, %rax             # rax = m
    movq %rax, %r11
    andq $-4, %r11              # r11 = m & ~3 (number of vector elements)
    xorl %eax, %eax             # j = 0

    # Vector clear
    vpxor %ymm0, %ymm0, %ymm0
.Lclear_vec:
    cmpq %rax, %r11
    jle .Lclear_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq $4, %rax
    jmp .Lclear_vec

.Lclear_scalar:
    cmpq %rax, %rdi
    jle .Lclear_done
    movq $0, (%rcx,%rax,8)
    incq %rax
    jmp .Lclear_scalar
.Lclear_done:

    # ---- Main loop over rows ----
    movq %rsi, %rsi             # rsi = n rows remaining
.Lrow_loop:
    testq %rsi, %rsi
    jz .Ldone

    # ymm2 = 0 (dot product)
    vpxor %ymm2, %ymm2, %ymm2
    # broadcast r[i]
    vbroadcastsd (%r10), %ymm3

    # Vector part
    xorl %eax, %eax             # j = 0
.Lvec_loop:
    cmpq %rax, %r11
    jle .Lvec_done
    vmovupd (%rdx,%rax,8), %ymm4       # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm5        # p[j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2         # accumulate dot
    vmulpd %ymm4, %ymm3, %ymm5         # A * r[i]
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    # Scalar tail - first reduce ymm2 using vextractf128
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm0
    # Now xmm0 has doubles [0+2, 1+3]
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # xmm0 now has sum of all 4 doubles in both lanes

    # scalar loop
.Lscalar_loop:
    cmpq %rax, %rdi
    jle .Lscalar_done
    movsd (%rdx,%rax,8), %xmm1       # A[i][j]
    mulsd (%r9,%rax,8), %xmm1        # A * p[j]
    addsd %xmm1, %xmm0               # accumulate dot
    movsd (%rdx,%rax,8), %xmm1       # A[i][j]
    mulsd %xmm3, %xmm1               # A * r[i]
    addsd (%rcx,%rax,8), %xmm1
    movsd %xmm1, (%rcx,%rax,8)
    incq %rax
    jmp .Lscalar_loop
.Lscalar_done:

    # store q[i] - use xmm0 first element
    movsd %xmm0, (%r8)
    # advance pointers
    leaq (%rdx,%rdi,8), %rdx        # A += m*8
    addq $8, %r8
    addq $8, %r10
    decq %rsi
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret
