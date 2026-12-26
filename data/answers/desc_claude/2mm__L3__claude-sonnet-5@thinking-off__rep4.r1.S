# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV args:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = tmp
#   r9  = A
#   stack: 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D   (at entry, before any push)
#
# tmp[i,j] = sum_k A[i,k]*B[k,j] * alpha
# D[i,l] = D[i,l]*beta + sum_j tmp[i,j]*C[j,l]

.text
.globl mm2
.type mm2,@function
mm2:
    # Read the stack args FIRST, before pushing anything, using scratch regs
    # that are not yet needed (rax, r10, r11 are caller-saved and free here).
    mov 8(%rsp),  %rax      # B
    mov 16(%rsp), %r10      # C
    mov 24(%rsp), %r11      # D

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # (stack now 8-byte aligned call frame unaffected since we don't call anything)

    # Now assign permanent registers for the whole function:
    #   r12 = ni
    #   r13 = nj
    #   rbp = nk
    #   rbx = nl
    #   r14 = tmp
    #   r15 = A
    #   r9  = B   (was in rax)
    #   r8  = C   (was in r10)   -- but r8 currently holds tmp! copy tmp out first.
    # Let's be careful with order:

    mov %r8, %r14           # tmp  (r8 arg -> r14)   [do this before reusing r8]
    mov %r9, %r15           # A    (r9 arg -> r15)   [do this before reusing r9]

    mov %rdi, %r12           # ni
    mov %rsi, %r13           # nj
    mov %rdx, %rbp           # nk
    mov %rcx, %rbx           # nl

    mov %rax, %r9            # B
    mov %r10, %r8            # C
    # %r11 already holds D; keep it in r11 (r11 not otherwise used long-term... but we
    # need many temp regs for loops. Let's move D to a safe permanent reg too.)
    # Permanent registers in use so far: r12(ni) r13(nj) rbp(nk) rbx(nl) r14(tmp) r15(A)
    # r9(B) r8(C). We still need one more permanent slot for D. Use r11 itself as D,
    # since nothing else will claim r11 permanently; just avoid using r11 as scratch.

    # xmm: alpha/beta need to survive; copy them to high xmm regs not used by our math temps.
    vmovapd %xmm0, %xmm14    # alpha
    vmovapd %xmm1, %xmm15    # beta

    # Summary of permanent registers for rest of function:
    #   r12 = ni
    #   r13 = nj
    #   rbp = nk
    #   rbx = nl
    #   r14 = tmp
    #   r15 = A
    #   r9  = B
    #   r8  = C
    #   r11 = D
    #   xmm14 = alpha, xmm15 = beta
    # Scratch (freely usable): rax, rcx, rdx, rsi, rdi, r10
    # xmm0..xmm13 freely usable as scratch.

    # ---- Step 1: tmp = alpha * (A * B) ----
    xor %rax, %rax          # i = 0
.Louter1:
    cmp %r12, %rax
    jge .Lstep2

    # zero tmp row i:  ptr = tmp + i*nj
    mov %rax, %rcx
    imul %r13, %rcx
    lea (%r14,%rcx,8), %rsi     # tmp row ptr (rsi = scratch row pointer)
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rcx, %rcx
.Lzero_loop:
    mov %r13, %rdx
    sub %rcx, %rdx
    cmp $4, %rdx
    jl .Lzero_tail
    vmovupd %ymm0, (%rsi,%rcx,8)
    add $4, %rcx
    jmp .Lzero_loop
.Lzero_tail:
    cmp %r13, %rcx
    jge .Lzero_done
    vmovsd %xmm0, (%rsi,%rcx,8)
    inc %rcx
    jmp .Lzero_tail
.Lzero_done:

    xor %rdx, %rdx          # k = 0
.Lk_loop:
    cmp %rbp, %rdx
    jge .Lk_done

    # aik = A[i*nk + k]
    mov %rax, %rcx
    imul %rbp, %rcx
    add %rdx, %rcx
    vmovsd (%r15,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B row k ptr = B + k*nj
    mov %rdx, %rcx
    imul %r13, %rcx
    lea (%r9,%rcx,8), %rdi

    # tmp row i ptr = tmp + i*nj
    mov %rax, %rcx
    imul %r13, %rcx
    lea (%r14,%rcx,8), %rsi

    xor %rcx, %rcx
.Lj_loop:
    mov %r13, %r10
    sub %rcx, %r10
    cmp $4, %r10
    jl .Lj_tail
    vmovupd (%rdi,%rcx,8), %ymm2
    vmovupd (%rsi,%rcx,8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)
    add $4, %rcx
    jmp .Lj_loop
.Lj_tail:
    cmp %r13, %rcx
    jge .Lj_done
    vmovsd (%rdi,%rcx,8), %xmm2
    vmovsd (%rsi,%rcx,8), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd %xmm3, (%rsi,%rcx,8)
    inc %rcx
    jmp .Lj_tail
.Lj_done:

    inc %rdx
    jmp .Lk_loop
.Lk_done:

    # scale tmp row i by alpha
    mov %rax, %rcx
    imul %r13, %rcx
    lea (%r14,%rcx,8), %rsi
    vbroadcastsd %xmm14, %ymm1   # alpha
    xor %rcx, %rcx
.Lscale_loop:
    mov %r13, %r10
    sub %rcx, %r10
    cmp $4, %r10
    jl .Lscale_tail
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    add $4, %rcx
    jmp .Lscale_loop
.Lscale_tail:
    cmp %r13, %rcx
    jge .Lscale_done
    vmovsd (%rsi,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rcx,8)
    inc %rcx
    jmp .Lscale_tail
.Lscale_done:

    inc %rax
    jmp .Louter1

.Lstep2:
    # ---- Step 2: D = D*beta + tmp*C ----
    xor %rax, %rax   # i = 0
.Louter2:
    cmp %r12, %rax
    jge .Ldone

    # D row i ptr = D + i*nl
    mov %rax, %rcx
    imul %rbx, %rcx
    lea (%r11,%rcx,8), %rsi

    vbroadcastsd %xmm15, %ymm1   # beta
    xor %rcx, %rcx
.Lbeta_loop:
    mov %rbx, %r10
    sub %rcx, %r10
    cmp $4, %r10
    jl .Lbeta_tail
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    add $4, %rcx
    jmp .Lbeta_loop
.Lbeta_tail:
    cmp %rbx, %rcx
    jge .Lbeta_done
    vmovsd (%rsi,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rcx,8)
    inc %rcx
    jmp .Lbeta_tail
.Lbeta_done:

    xor %rdi, %rdi   # j = 0
.Lj2_loop:
    cmp %r13, %rdi
    jge .Lj2_done

    # tij = tmp[i*nj+j]
    mov %rax, %rcx
    imul %r13, %rcx
    add %rdi, %rcx
    vmovsd (%r14,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row j ptr = C + j*nl
    mov %rdi, %rcx
    imul %rbx, %rcx
    lea (%r8,%rcx,8), %r10      # C row ptr (r10 scratch here is fine, not used elsewhere in this block)

    # D row i ptr (recompute, since rsi may have been overwritten above? it wasn't, but recompute for clarity)
    mov %rax, %rcx
    imul %rbx, %rcx
    lea (%r11,%rcx,8), %rsi

    xor %rcx, %rcx
.Ll_loop:
    mov %rbx, %rdx
    sub %rcx, %rdx
    cmp $4, %rdx
    jl .Ll_tail
    vmovupd (%r10,%rcx,8), %ymm3
    vmovupd (%rsi,%rcx,8), %ymm4
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%rsi,%rcx,8)
    add $4, %rcx
    jmp .Ll_loop
.Ll_tail:
    cmp %rbx, %rcx
    jge .Ll_done
    vmovsd (%r10,%rcx,8), %xmm3
    vmovsd (%rsi,%rcx,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd %xmm4, (%rsi,%rcx,8)
    inc %rcx
    jmp .Ll_tail
.Ll_done:

    inc %rdi
    jmp .Lj2_loop
.Lj2_done:

    inc %rax
    jmp .Louter2

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm2, .-mm2
