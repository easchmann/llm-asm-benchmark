.section .rodata
.align 8
.Lthird:
    .double 0.333333333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    vbroadcastsd .Lthird(%rip), %ymm0   # ymm0 = {1/3,1/3,1/3,1/3}

    lea -2(%rsi), %r9       # r9 = n-2   (LIMIT: last index to write, inclusive)
    lea -3(%r9), %r10       # r10 = LIMIT-3 (VLIMIT: last starting index for a 4-wide vector step)

    mov %rdi, %r11           # r11 = tsteps counter (tsteps >= 1 guaranteed)

.Lts_loop:
    # ---------------- Sweep: B[i] <- (A[i-1]+A[i]+A[i+1])/3,  A in rdx, B in rcx ----------------
    mov $1, %r8
.Lsw1_vec:
    cmp %r10, %r8
    jg .Lsw1_rem
    lea -8(%rdx,%r8,8), %rax
    vmovupd (%rax), %ymm1         # A[i-1 .. i+2]
    vmovupd 8(%rax), %ymm2        # A[i   .. i+3]
    vmovupd 16(%rax), %ymm3       # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    lea (%rcx,%r8,8), %rax
    vmovupd %ymm4, (%rax)         # B[i .. i+3]
    add $4, %r8
    jmp .Lsw1_vec
.Lsw1_rem:
    cmp %r9, %r8
    jg .Lsw1_done
    lea -8(%rdx,%r8,8), %rax
    vmovsd (%rax), %xmm1
    vmovsd 8(%rax), %xmm2
    vmovsd 16(%rax), %xmm3
    vaddsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    lea (%rcx,%r8,8), %rax
    vmovsd %xmm4, (%rax)
    inc %r8
    jmp .Lsw1_rem
.Lsw1_done:

    # ---------------- Sweep: A[i] <- (B[i-1]+B[i]+B[i+1])/3,  B in rcx, A in rdx ----------------
    mov $1, %r8
.Lsw2_vec:
    cmp %r10, %r8
    jg .Lsw2_rem
    lea -8(%rcx,%r8,8), %rax
    vmovupd (%rax), %ymm1         # B[i-1 .. i+2]
    vmovupd 8(%rax), %ymm2        # B[i   .. i+3]
    vmovupd 16(%rax), %ymm3       # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    lea (%rdx,%r8,8), %rax
    vmovupd %ymm4, (%rax)         # A[i .. i+3]
    add $4, %r8
    jmp .Lsw2_vec
.Lsw2_rem:
    cmp %r9, %r8
    jg .Lsw2_done
    lea -8(%rcx,%r8,8), %rax
    vmovsd (%rax), %xmm1
    vmovsd 8(%rax), %xmm2
    vmovsd 16(%rax), %xmm3
    vaddsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    lea (%rdx,%r8,8), %rax
    vmovsd %xmm4, (%rax)
    inc %r8
    jmp .Lsw2_rem
.Lsw2_done:

    dec %r11
    jnz .Lts_loop

    vzeroupper
    ret
.size jacobi1d, .-jacobi1d
