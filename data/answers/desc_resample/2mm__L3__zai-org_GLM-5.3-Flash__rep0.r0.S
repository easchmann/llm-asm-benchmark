# mm2: D = beta*D + (tmp @ C), where tmp = alpha * (A @ B)
# tmp (ni x nj) is used as scratch space for the intermediate product.
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX/AVX2 (no AVX-512, no FMA required).

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # stack args (after 6 pushes = 48 bytes + return address at rsp):
    # B at rsp+56, C at rsp+64, D at rsp+72
    mov 56(%rsp), %rbx      # B  (nk x nj)
    mov 64(%rsp), %r12      # C  (nj x nl)
    mov 72(%rsp), %r13      # D  (ni x nl)

    mov %rdi, %r15          # save ni

    vbroadcastsd %xmm0, %ymm13   # alpha broadcast to all lanes
    vbroadcastsd %xmm1, %ymm14   # beta broadcast to all lanes

    # ---------------- phase 1: tmp = alpha * (A @ B) ----------------
    # rdi = ni counter, rsi = nj, rdx = nk
    # r8  = running tmp row base, r9 = running A row base
.Lp1_i:
    mov %r8, %r14           # r14 = tmp row pointer
    mov %r9, %r10           # r10 = A row pointer
    mov %rbx, %rbp          # rbp = B row pointer (starts at B)
    mov %rdx, %r11          # r11 = k counter (nk)

    # zero tmp row i  (tmp[i][:] = 0)
    vxorpd %xmm2, %xmm2, %xmm2
    mov %rsi, %rax
.Lzero_vec:
    cmp $4, %rax
    jb .Lzero_tail
    vmovupd %ymm2, (%r14)
    add $32, %r14
    sub $4, %rax
    jmp .Lzero_vec
.Lzero_tail:
    test %rax, %rax
    jz .Lzero_done
    vmovsd %xmm2, (%r14)
    add $8, %r14
    dec %rax
    jmp .Lzero_tail
.Lzero_done:
    mov %r8, %r14           # rewind tmp row pointer to row start

    # for k in 0..nk-1:  tmp[i][:] += A[i][k] * B[k][:]
.Lp1_k:
    vmovsd (%r10), %xmm0    # a = A[i][k]
    add $8, %r10
    vbroadcastsd %xmm0, %ymm0
    mov %rsi, %rax          # j = nj
.Laxpy_vec:
    cmp $4, %rax
    jb .Laxpy_tail
    vmovupd (%rbp), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r14), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14)
    add $32, %rbp
    add $32, %r14
    sub $4, %rax
    jmp .Laxpy_vec
.Laxpy_tail:
    test %rax, %rax
    jz .Laxpy_done
    vmovsd (%rbp), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r14), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r14)
    add $8, %rbp
    add $8, %r14
    dec %rax
    jmp .Laxpy_tail
.Laxpy_done:
    dec %r11
    jnz .Lp1_k

    # tmp[i][:] *= alpha
    mov %r8, %r14
    mov %rsi, %rax
.Lalp_vec:
    cmp $4, %rax
    jb .Lalp_tail
    vmovupd (%r14), %ymm0
    vmulpd %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)
    add $32, %r14
    sub $4, %rax
    jmp .Lalp_vec
.Lalp_tail:
    test %rax, %rax
    jz .Lalp_done
    vmovsd (%r14), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vmovsd %xmm0, (%r14)
    add $8, %r14
    dec %rax
    jmp .Lalp_tail
.Lalp_done:
    lea (%r8, %rsi, 8), %r8     # next tmp row
    lea (%r9, %rdx, 8), %r9     # next A row
    dec %rdi
    jnz .Lp1_i

    # ---------------- phase 2: D = beta*D + tmp @ C ----------------
    # r8 currently = tmp end; rewind it to tmp base
    mov %r15, %rax
    imul %rsi, %rax            # ni*nj
    shl $3, %rax
    sub %rax, %r8              # r8 = tmp base
    mov %r15, %rdi             # i counter = ni
    mov %r13, %r9              # r9 = running D row base

.Lp2_i:
    mov %r8, %r14              # r14 = tmp row pointer
    mov %r9, %rbp              # rbp = D row pointer

    # D[i][:] *= beta
    mov %rcx, %rax
.Lsc_vec:
    cmp $4, %rax
    jb .Lsc_tail
    vmovupd (%rbp), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp)
    add $32, %rbp
    sub $4, %rax
    jmp .Lsc_vec
.Lsc_tail:
    test %rax, %rax
    jz .Lsc_done
    vmovsd (%rbp), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp)
    add $8, %rbp
    dec %rax
    jmp .Lsc_tail
.Lsc_done:
    mov %r9, %rbp              # rewind D row pointer to row start
    mov %r12, %r11             # r11 = running C row pointer
    mov %rsi, %r10             # r10 = j counter (nj)

    # for j in 0..nj-1: D[i][:] += tmp[i][j] * C[j][:]
.Lp2_j:
    vmovsd (%r14), %xmm0       # t = tmp[i][j]
    add $8, %r14
    vbroadcastsd %xmm0, %ymm0
    mov %rcx, %rax             # l = nl
.Lacc_vec:
    cmp $4, %rax
    jb .Lacc_tail
    vmovupd (%r11), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rbp), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)
    add $32, %r11
    add $32, %rbp
    sub $4, %rax
    jmp .Lacc_vec
.Lacc_tail:
    test %rax, %rax
    jz .Lacc_done
    vmovsd (%r11), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rbp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rbp)
    add $8, %r11
    add $8, %rbp
    dec %rax
    jmp .Lacc_tail
.Lacc_done:
    dec %r10
    jnz .Lp2_j

    # rbp now = end of D row i = start of row i+1; r14 = end of tmp row i
    mov %rbp, %r9              # next D row
    mov %r14, %r8              # next tmp row
    dec %rdi
    jnz .Lp2_i

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2
