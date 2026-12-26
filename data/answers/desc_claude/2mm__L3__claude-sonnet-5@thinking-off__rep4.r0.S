# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Args (SysV):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = tmp
#   r9  = A
#   (stack) B, C, D
#
# tmp[i,j] = sum_k A[i,k]*B[k,j] * alpha
# D[i,l] = D[i,l]*beta + sum_j tmp[i,j]*C[j,l]

.text
.globl mm2
.type mm2,@function
mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi

    # save args to stack-independent regs
    mov %rdi, %r10          # ni
    mov %rsi, %r11          # nj
    mov %rdx, %r12          # nk
    mov %rcx, %r13          # nl
    # xmm0 = alpha, xmm1 = beta
    movsd %xmm0, -8(%rsp)   # spill alpha (careful: rsp changed by pushes, but fine, not used again by name)
    mov %r8, %r14           # tmp
    mov %r9, %r15           # A

    mov 64(%rsp), %rbx      # B   (after 6 pushes of 8 bytes = 48, plus return addr 8 = 56... compute below)
    # Stack layout after prologue:
    # before our pushes: [ret addr][B][C][D] at 8(%rsp),16(%rsp),24(%rsp) at entry
    # We pushed rbp,rbx,r12,r13,r14,r15,rdi,rsi = 8 pushes = 64 bytes
    # So original 8(%rsp) -> now 8+64=72(%rsp)
    # original 16(%rsp) -> 16+64=80(%rsp)
    # original 24(%rsp) -> 24+64=88(%rsp)
    mov 72(%rsp), %rbx      # B
    mov 80(%rsp), %rcx      # C  (will move to safe reg)
    mov 88(%rsp), %rdx      # D

    # now assign stable regs:
    # r10 = ni, r11 = nj, r12 = nk, r13 = nl, r14 = tmp, r15 = A
    # rbx = B, need C and D in other regs
    push %rcx   # save C
    push %rdx   # save D
    # after these two pushes, adjust nothing else since we're done reading stack args

    pop %rdx    # D
    pop %rcx    # C
    # now rcx = C, rdx = D, rbx = B

    movsd -8(%rsp), %xmm8   # alpha restored into xmm8 (note: -8(%rsp) still valid, below current rsp but not clobbered)
    # Actually let's be safe: re-load alpha/beta from original xmm regs before they were overwritten.
    # We already spilled alpha to -8(%rsp). beta is still in xmm1 untouched so far.
    movapd %xmm1, %xmm9     # beta

    # xmm8 = alpha, xmm9 = beta

    # ---- Step 1: tmp = alpha * (A * B) ----
    # for i in 0..ni-1:
    #   for j in 0..nj-1: tmp[i,j] = 0
    #   for k in 0..nk-1:
    #     aik = A[i,k]
    #     for j in 0..nj-1: tmp[i,j] += aik*B[k,j]
    #   for j in 0..nj-1: tmp[i,j] *= alpha

    xor %rax, %rax          # i = 0
.Louter1:
    cmp %r10, %rax
    jge .Lstep2

    # zero tmp row i
    mov %rax, %r8
    imul %r11, %r8           # i*nj
    lea (%r14,%r8,8), %r9    # tmp row ptr
    xor %rcx, %rcx           # j = 0
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_loop:
    mov %r11, %rsi
    sub %rcx, %rsi
    cmp $4, %rsi
    jl .Lzero_tail
    vmovupd %ymm0, (%r9,%rcx,8)
    add $4, %rcx
    jmp .Lzero_loop
.Lzero_tail:
    cmp %r11, %rcx
    jge .Lzero_done
    vmovsd %xmm0, (%r9,%rcx,8)
    inc %rcx
    jmp .Lzero_tail
.Lzero_done:

    xor %rdx, %rdx          # k = 0
.Lk_loop:
    cmp %r12, %rdx
    jge .Lk_done

    # aik = A[i*nk + k]
    mov %rax, %r8
    imul %r12, %r8
    add %rdx, %r8
    vmovsd (%r15,%r8,8), %xmm1    # aik
    vbroadcastsd %xmm1, %ymm1

    # B row k ptr
    mov %rdx, %r8
    imul %r11, %r8
    lea (%rbx,%r8,8), %r8         # B + k*nj

    # tmp row i ptr
    mov %rax, %r9
    imul %r11, %r9
    lea (%r14,%r9,8), %r9         # tmp + i*nj

    xor %rcx, %rcx
.Lj_loop:
    mov %r11, %rsi
    sub %rcx, %rsi
    cmp $4, %rsi
    jl .Lj_tail
    vmovupd (%r8,%rcx,8), %ymm2
    vmovupd (%r9,%rcx,8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r9,%rcx,8)
    add $4, %rcx
    jmp .Lj_loop
.Lj_tail:
    cmp %r11, %rcx
    jge .Lj_done
    vmovsd (%r8,%rcx,8), %xmm2
    vmovsd (%r9,%rcx,8), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd %xmm3, (%r9,%rcx,8)
    inc %rcx
    jmp .Lj_tail
.Lj_done:

    inc %rdx
    jmp .Lk_loop
.Lk_done:

    # scale tmp row i by alpha
    mov %rax, %r8
    imul %r11, %r8
    lea (%r14,%r8,8), %r9
    vbroadcastsd %xmm8, %ymm1   # alpha broadcast (alpha stored in xmm8)
    xor %rcx, %rcx
.Lscale_loop:
    mov %r11, %rsi
    sub %rcx, %rsi
    cmp $4, %rsi
    jl .Lscale_tail
    vmovupd (%r9,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rcx,8)
    add $4, %rcx
    jmp .Lscale_loop
.Lscale_tail:
    cmp %r11, %rcx
    jge .Lscale_done
    vmovsd (%r9,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%rcx,8)
    inc %rcx
    jmp .Lscale_tail
.Lscale_done:

    inc %rax
    jmp .Louter1

.Lstep2:
    # ---- Step 2: D = D*beta + tmp*C ----
    # for i in 0..ni-1:
    #   for l: D[i,l] *= beta
    #   for j in 0..nj-1:
    #     tij = tmp[i,j]
    #     for l: D[i,l] += tij * C[j,l]

    xor %rax, %rax   # i = 0
.Louter2:
    cmp %r10, %rax
    jge .Ldone

    # D row i ptr
    mov %rax, %r8
    imul %r13, %r8
    lea (%rdx,%r8,8), %r9        # D + i*nl   (rdx holds D ptr base)

    vbroadcastsd %xmm9, %ymm1    # beta
    xor %rsi, %rsi
.Lbeta_loop:
    mov %r13, %r8
    sub %rsi, %r8
    cmp $4, %r8
    jl .Lbeta_tail
    vmovupd (%r9,%rsi,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rsi,8)
    add $4, %rsi
    jmp .Lbeta_loop
.Lbeta_tail:
    cmp %r13, %rsi
    jge .Lbeta_done
    vmovsd (%r9,%rsi,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%rsi,8)
    inc %rsi
    jmp .Lbeta_tail
.Lbeta_done:

    xor %rdi, %rdi   # j = 0
.Lj2_loop:
    cmp %r11, %rdi
    jge .Lj2_done

    # tij = tmp[i*nj+j]
    mov %rax, %r8
    imul %r11, %r8
    add %rdi, %r8
    vmovsd (%r14,%r8,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row j ptr
    mov %rdi, %r8
    imul %r13, %r8
    lea (%rcx,%r8,8), %r8        # C + j*nl   (rcx holds C ptr)

    xor %rsi, %rsi
.Ll_loop:
    mov %r13, %r12   # temporarily reuse r12? NO r12 holds nk, must not clobber.
    jmp .Ll_loop_safe
.Ll_loop_safe:
    mov %r13, %rbp
    sub %rsi, %rbp
    cmp $4, %rbp
    jl .Ll_tail
    vmovupd (%r8,%rsi,8), %ymm3
    vmovupd (%r9,%rsi,8), %ymm4
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%r9,%rsi,8)
    add $4, %rsi
    jmp .Ll_loop_safe
.Ll_tail:
    cmp %r13, %rsi
    jge .Ll_done
    vmovsd (%r8,%rsi,8), %xmm3
    vmovsd (%r9,%rsi,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd %xmm4, (%r9,%rsi,8)
    inc %rsi
    jmp .Ll_tail
.Ll_done:

    inc %rdi
    jmp .Lj2_loop
.Lj2_done:

    inc %rax
    jmp .Louter2

.Ldone:
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm2, .-mm2
