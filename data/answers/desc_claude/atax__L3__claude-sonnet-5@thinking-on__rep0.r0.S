.text
.globl atax
.type atax,@function
atax:
    # Args (SysV AMD64):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = x
    #   r8  = y
    #   r9  = tmp

    # ---------------- zero y[0..n-1] ----------------
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r11, %r11
.Lzero_vec:
    leaq 4(%r11), %rax
    cmpq %rsi, %rax
    jg .Lzero_scalar
    vmovupd %ymm0, (%r8,%r11,8)
    movq %rax, %r11
    jmp .Lzero_vec
.Lzero_scalar:
    cmpq %rsi, %r11
    jge .Lzero_done
    vmovsd %xmm0, (%r8,%r11,8)
    incq %r11
    jmp .Lzero_scalar
.Lzero_done:

    movq %rdx, %r10        # r10 = row pointer, starts at A
    xorq %rax, %rax        # rax = i

.Louter:
    cmpq %rdi, %rax
    jge .Ldone_outer

    # ---------- tmp[i] = dot(row_i, x) ----------
    vxorpd %ymm1, %ymm1, %ymm1
    xorq %r11, %r11
.Ldot_vec:
    leaq 4(%r11), %rdx
    cmpq %rsi, %rdx
    jg .Ldot_hsum
    vmovupd (%r10,%r11,8), %ymm2
    vmovupd (%rcx,%r11,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    movq %rdx, %r11
    jmp .Ldot_vec
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovapd %xmm4, %xmm0
.Ldot_scalar:
    cmpq %rsi, %r11
    jge .Ldot_store
    vmovsd (%r10,%r11,8), %xmm2
    vmovsd (%rcx,%r11,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %r11
    jmp .Ldot_scalar
.Ldot_store:
    vmovsd %xmm0, (%r9,%rax,8)

    # ---------- y[j] += A[i][j] * tmp[i] ----------
    vbroadcastsd (%r9,%rax,8), %ymm5
    xorq %r11, %r11
.Lacc_vec:
    leaq 4(%r11), %rdx
    cmpq %rsi, %rdx
    jg .Lacc_scalar
    vmovupd (%r10,%r11,8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vmovupd (%r8,%r11,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r8,%r11,8)
    movq %rdx, %r11
    jmp .Lacc_vec
.Lacc_scalar:
    cmpq %rsi, %r11
    jge .Lacc_done
    vmovsd (%r10,%r11,8), %xmm6
    vmovsd (%r9,%rax,8), %xmm8
    vmulsd %xmm8, %xmm6, %xmm6
    vmovsd (%r8,%r11,8), %xmm7
    vaddsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%r8,%r11,8)
    incq %r11
    jmp .Lacc_scalar
.Lacc_done:

    leaq (%r10,%rsi,8), %r10   # advance row pointer by n doubles
    incq %rax
    jmp .Louter

.Ldone_outer:
    vzeroupper
    ret

.size atax, .-atax
