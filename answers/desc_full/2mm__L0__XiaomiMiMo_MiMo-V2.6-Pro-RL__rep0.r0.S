        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---------------- System V arguments ----------------
        #   rdi = ni   rsi = nj   rdx = nk   rcx = nl
        #   xmm0 = alpha   xmm1 = beta
        #   r8 = tmp   r9 = A
        #   8(%rsp_entry)=B  16(%rsp_entry)=C  24(%rsp_entry)=D
        # after the six pushes:  B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
        #
        # xmm0/xmm1 are kept untouched for the whole function.
        # All other temporaries use xmm/ymm 2..6, so AVX-SSE mixing is safe.
        # ----------------------------------------------------

        movq    %rdi, %r13              # r13 = ni
        movq    %rsi, %r14              # r14 = nj
        movq    %rdx, %rbx              # rbx = nk   (phase 1 loop bound)
        movq    %rcx, %r15              # r15 = nl
        movq    %r9,  %rbp              # rbp = running pointer into A

        # ============ Phase 1:  tmp = alpha * A * B ============
        # loop order i -> k -> j, inner loop vectorised over j
        # (B row k and tmp row i are both contiguous in j)
        movq    56(%rsp), %r12          # r12 = running pointer into B
        movq    %r8, %r9                # r9  = running pointer into tmp rows
        movq    %r14, %r11
        shlq    $3, %r11                # r11 = nj*8  (tmp and B row stride)
        movq    %rbx, %rdx
        shlq    $3, %rdx                # rdx = nk*8  (A row stride)

        xorl    %eax, %eax              # i = 0
.Lp1_i:
        cmpq    %r13, %rax
        jge     .Lp2

        # ---- zero the whole tmp row (nj doubles) ----
        movq    %r9, %rdi
        movq    %r14, %rcx
        vpxor   %ymm2, %ymm2, %ymm2
        cmpq    $4, %rcx
        jb      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lzero_vec
.Lzero_tail:
        testq   %rcx, %rcx
        jz      .Lzero_done
.Lzero_scalar:
        movq    $0, (%rdi)              # IEEE +0.0
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lzero_scalar
.Lzero_done:

        # ---- k loop ----
        xorl    %esi, %esi              # k = 0
.Lp1_k:
        cmpq    %rbx, %rsi
        jge     .Lp1_k_end

        # scal = alpha * A[i][k]  (same rounding order as the C code)
        vmulsd  %xmm0, (%rbp,%rsi,8), %xmm2
        vbroadcastsd %xmm2, %ymm3       # ymm3 = scal x 4

        movq    %r9, %rdi               # dest = tmp row i
        movq    %r12, %r10              # src  = B row k
        movq    %r14, %rcx              # count = nj

        cmpq    $8, %rcx
        jb      .Lax_vec4
.Lax_vec8:
        vmovupd  0(%r10), %ymm5
        vmovupd 32(%r10), %ymm6
        vmulpd  %ymm3, %ymm5, %ymm5     # scal * B[j..]
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd   0(%rdi), %ymm5, %ymm5  # += tmp[j..]
        vaddpd  32(%rdi), %ymm6, %ymm6
        vmovupd %ymm5,  0(%rdi)
        vmovupd %ymm6, 32(%rdi)
        addq    $64, %rdi
        addq    $64, %r10
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lax_vec8
.Lax_vec4:
        cmpq    $4, %rcx
        jb      .Lax_tail
        vmovupd (%r10), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  (%rdi), %ymm5, %ymm5
        vmovupd %ymm5, (%rdi)
        addq    $32, %rdi
        addq    $32, %r10
        subq    $4, %rcx
.Lax_tail:
        testq   %rcx, %rcx
        jz      .Lax_done
.Lax_tail_loop:
        vmovsd  (%r10), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5     # scal * B[j]
        vaddsd  (%rdi), %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10
        decq    %rcx
        jnz     .Lax_tail_loop
.Lax_done:
        addq    %r11, %r12              # next row of B
        incq    %rsi
        jmp     .Lp1_k
.Lp1_k_end:
        addq    %r11, %r9               # next row of tmp
        addq    %rdx, %rbp              # next row of A
        incq    %rax
        jmp     .Lp1_i

        # ============ Phase 2:  D = beta * D + tmp * C ============
        # loop order i -> k -> j, inner loop vectorised over j
        # (C row k and D row i are both contiguous in j)
.Lp2:
        movq    64(%rsp), %r12          # r12 = running pointer into C
        movq    72(%rsp), %rbp          # rbp = running pointer into D
        movq    %r8, %r9                # r9  = running pointer into tmp rows
        movq    %r15, %rdx
        shlq    $3, %rdx                # rdx = nl*8 (D and C row stride)
        movq    %r14, %rbx
        shlq    $3, %rbx                # rbx = nj*8 (tmp row stride)

        xorl    %eax, %eax              # i = 0
.Lp2_i:
        cmpq    %r13, %rax
        jge     .Ldone

        # ---- D[i][:] *= beta ----
        movq    %rbp, %rdi
        movq    %r15, %rcx              # count = nl
        vbroadcastsd %xmm1, %ymm4
        cmpq    $4, %rcx
        jb      .Lscl_tail
.Lscl_vec:
        vmovupd (%rdi), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lscl_vec
.Lscl_tail:
        testq   %rcx, %rcx
        jz      .Lscl_done
.Lscl_tail_loop:
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lscl_tail_loop
.Lscl_done:

        # ---- k loop over nj ----
        xorl    %esi, %esi              # k = 0
.Lp2_k:
        cmpq    %r14, %rsi
        jge     .Lp2_k_end

        vmovsd  (%r9,%rsi,8), %xmm2     # s = tmp[i][k]
        vbroadcastsd %xmm2, %ymm3       # ymm3 = s x 4

        movq    %rbp, %rdi              # dest = D row i
        movq    %r12, %r10              # src  = C row k
        movq    %r15, %rcx              # count = nl

        cmpq    $8, %rcx
        jb      .Lax2_vec4
.Lax2_vec8:
        vmovupd  0(%r10), %ymm5
        vmovupd 32(%r10), %ymm6
        vmulpd  %ymm3, %ymm5, %ymm5     # s * C[j..]
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd   0(%rdi), %ymm5, %ymm5  # += D[j..]
        vaddpd  32(%rdi), %ymm6, %ymm6
        vmovupd %ymm5,  0(%rdi)
        vmovupd %ymm6, 32(%rdi)
        addq    $64, %rdi
        addq    $64, %r10
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lax2_vec8
.Lax2_vec4:
        cmpq    $4, %rcx
        jb      .Lax2_tail
        vmovupd (%r10), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  (%rdi), %ymm5, %ymm5
        vmovupd %ymm5, (%rdi)
        addq    $32, %rdi
        addq    $32, %r10
        subq    $4, %rcx
.Lax2_tail:
        testq   %rcx, %rcx
        jz      .Lax2_done
.Lax2_tail_loop:
        vmovsd  (%r10), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5     # s * C[j]
        vaddsd  (%rdi), %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10
        decq    %rcx
        jnz     .Lax2_tail_loop
.Lax2_done:
        addq    %rdx, %r12              # next row of C
        incq    %rsi
        jmp     .Lp2_k
.Lp2_k_end:
        addq    %rbx, %r9               # next row of tmp
        addq    %rdx, %rbp              # next row of D
        incq    %rax
        jmp     .Lp2_i

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
