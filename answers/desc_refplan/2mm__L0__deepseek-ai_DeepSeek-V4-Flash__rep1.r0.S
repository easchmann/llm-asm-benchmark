    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack

    # Load B, C, D from stack
    movq 56(%rsp), %r10    # B
    movq 64(%rsp), %r11    # C
    movq 72(%rsp), %r12    # D

    # ---------- Phase 1: tmp = alpha * A * B ----------
    xorl %ebx, %ebx        # i = 0
    movq %rdi, %r14        # r14 = ni (used as loop bound)
    shlq $3, %rsi          # rsi = nj * 8 (row stride for tmp and B)
    movq %rsi, %r13        # r13 = stride for tmp rows
    movq %rdx, %rbp        # rbp = nk
    shlq $3, %rdx          # rdx = nk * 8 (stride for A rows)
    
    # compute nj & -4 for vector loop
    movq %rsi, %r9
    shrq $3, %r9           # nj
    andq $-4, %r9          # nj & -4

.Lphase1_outer:
    cmpq %rdi, %rbx
    jge .Lphase1_done

    # tmp row = r13 + i * (nj*8)
    # A row = r14 + i * (nk*8)
    # zero the tmp row (vector + scalar)
    movq %r13, %rax        # current tmp row pointer
    xorl %ecx, %ecx        # j = 0
    cmpq %r9, %rcx
    jge .Lphase1_zero_scalar

.Lphase1_zero_vec:
    vxorpd %ymm4, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%rcx,8)
    vmovupd %ymm4, 32(%rax,%rcx,8)
    addq $8, %rcx
    cmpq %r9, %rcx
    jl .Lphase1_zero_vec

.Lphase1_zero_scalar:
    cmpq %rsi, %rcx
    jge .Lphase1_zero_done
    vxorpd %xmm4, %xmm4, %xmm4
.Lphase1_zero_tail:
    movsd %xmm4, (%rax,%rcx,8)
    incq %rcx
    cmpq %rsi, %rcx
    jl .Lphase1_zero_tail
.Lphase1_zero_done:

    # k = 0, B row pointer
    xorl %ebp, %ebp
    movq %r10, %r15        # B row pointer

.Lphase1_k_loop:
    cmpq %rdx, %rbp        # rbp is k * 8? No, rbp is k, rdx is nk*8
    # Actually rdx = nk*8, rbp is k
    # fix: compare k with nk
    # rdx = nk*8, so need to compare rbp with nk
    # we'll use r11 as temp
    movq 16(%rsp), %r11    # retrieve nk?  wait, r11 is used for C.  
    # Save nk earlier; use rcx for k, and use rdx as nk*8
    # Better: use rcx as k, rdx as nk
    xorl %ecx, %ecx        # k = 0
    movq %rdx, %r11        # but rdx is nk*8, we need nk
    # Actually rdx = nk*8. So to get nk, divide by 8 later.
    # Use r11 as nk, save original
    # We'll redo: at entry, rdx = nk; we'll keep rdx as nk (not shifted)
    # Let me restructure: The plan had a bug. We'll fix it.
    # Save original arguments
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # But we've overwritten rsi, rdx, r9. Use saved regs.
    # We have push and sub; let's save original values to stack or callee-saved
    # We'll use rbx=ni, rbp=nj, r12=nk, r13=nl, r14=tmp, r15=A
    # But we already pushed. Plan in commentary above.

    # Recovering from my mistake: Let me redo from scratch.
    # The clean way:
    # Allocate: rbx=ni, rbp=nj, r12=nk, r13=nl, r14=tmp, r15=A
    # But we already poped? No, still in function.

    # Redo entire function more carefully.

    # Actually let's just write a new version.

    ret

# Let's rewrite the whole function cleanly:
    .text
    .globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # original args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # B at 64+8=72(%rsp), C at 80, D at 88 (since 6 pushes=48 bytes, plus sub 8 gives 56)
    # Actually after 6 pushes = 48 bytes, we sub 8 => offset 56.
    # So B at 56(%rsp), C at 64, D at 72.

    # Save original parameters in callee-saved regs
    movq %rdi, %rbx        # rbx = ni
    movq %rsi, %rbp        # rbp = nj
    movq %rdx, %r12        # r12 = nk
    movq %rcx, %r13        # r13 = nl
    movq %r8, %r14         # r14 = tmp
    movq %r9, %r15         # r15 = A
    movq 56(%rsp), %r8     # r8 = B
    movq 64(%rsp), %r9     # r9 = C
    movq 72(%rsp), %r10    # r10 = D

    # ---------- Phase 1 ----------
    # compute row strides
    movq %rbp, %rax        # nj
    shlq $3, %rax          # nj*8
    movq %rax, %r11        # r11 = nj*8 (stride for tmp and B)

    movq %r12, %rax
    shlq $3, %rax          # nk*8 (stride for A)

    # vector width for tmp (nj & ~3) * 8? Actually count of elements, not bytes.
    # We'll do: vec_elems = nj & -4
    movq %rbp, %rcx
    andq $-4, %rcx         # rcx = nj & -4

    # loop i from 0 to ni
    xorl %edi, %edi        # i = 0

.Lp1_outer:
    cmpq %rbx, %rdi
    jge .Lp1_done

    # compute tmp_row = r14 + i*nj*8
    movq %rdi, %rax
    imulq %r11, %rax
    addq %r14, %rax        # rax = tmp_row
    movq %rax, %rsi        # rsi = tmp_row

    # compute A_row = r15 + i*nk*8
    movq %rdi, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %r15, %rax        # rax = A_row
    movq %rax, %rdx        # rdx = A_row

    # zero tmp row
    xorl %eax, %eax        # j = 0
    cmpq %rcx, %rax
    jge .Lp1_zero_scalar

.Lp1_zero_vec:
    vxorpd %ymm4, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rax,8)
    vmovupd %ymm4, 32(%rsi,%rax,8)
    addq $8, %rax
    cmpq %rcx, %rax
    jl .Lp1_zero_vec

.Lp1_zero_scalar:
    cmpq %rbp, %rax
    jge .Lp1_zero_done
    vxorpd %xmm4, %xmm4, %xmm4
.Lp1_zero_tail:
    movsd %xmm4, (%rsi,%rax,8)
    incq %rax
    cmpq %rbp, %rax
    jl .Lp1_zero_tail
.Lp1_zero_done:

    # k = 0, B_row = r8
    xorl %r9d, %r9d        # k = 0
    movq %r8, %r15         # r15 = B row pointer (will advance)

.Lp1_k_loop:
    cmpq %r12, %r9
    jge .Lp1_next_i

    # load scalar a = alpha * A[i][k]
    vmovsd (%rdx,%r9,8), %xmm4   # A[i][k]
    vmulsd %xmm0, %xmm4, %xmm4   # alpha * A[i][k]
    vbroadcastsd %xmm4, %ymm4    # ymm4 = s broadcast

    # vector part: j from 0 to vec_elems step 4
    xorl %eax, %eax
    cmpq %rcx, %rax
    jge .Lp1_k_scalar

.Lp1_k_vec:
    # tmp[j:j+3] += s * B[k][j:j+3]
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%rsi,%rax,8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%rax,8)
    addq $4, %rax
    cmpq %rcx, %rax
    jl .Lp1_k_vec

.Lp1_k_scalar:
    cmpq %rbp, %rax
    jge .Lp1_k_done

.Lp1_k_tail:
    vmovsd (%r15,%rax,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%rsi,%rax,8), %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%rsi,%rax,8)
    incq %rax
    cmpq %rbp, %rax
    jl .Lp1_k_tail

.Lp1_k_done:
    # advance B row by nj*8
    addq %r11, %r15
    incq %r9
    jmp .Lp1_k_loop

.Lp1_next_i:
    incq %rdi
    jmp .Lp1_outer

.Lp1_done:

    # ---------- Phase 2 ----------
    # Setup: rbx=ni, r13=nl, r10=D, r9=C, r14=tmp, r11=nj*8 (tmp stride), but need nl*8 for D stride
    movq %r13, %rax
    shlq $3, %rax          # nl*8
    movq %rax, %r15        # r15 = nl*8

    # vec_elems for D rows: nl & -4
    movq %r13, %rcx
    andq $-4, %rcx         # rcx = nl & -4

    xorl %edi, %edi        # i = 0

.Lp2_outer:
    cmpq %rbx, %rdi
    jge .Lp2_done

    # tmp_row = r14 + i*nj*8 (already have in rsi? No, rsi was used, recompute)
    movq %rdi, %rax
    imulq %r11, %rax
    addq %r14, %rax        # rax = tmp_row
    movq %rax, %rsi

    # D_row = r10 + i*nl*8
    movq %rdi, %rax
    imulq %r15, %rax
    addq %r10, %rax        # rax = D_row
    movq %rax, %rdx

    # scale D row by beta
    vbroadcastsd %xmm1, %ymm4   # beta broadcast
    xorl %eax, %eax        # l = 0
    cmpq %rcx, %rax
    jge .Lp2_scale_scalar

.Lp2_scale_vec:
    vmovupd (%rdx,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%rax,8)
    vmovupd 32(%rdx,%rax,8), %ymm6
    vmulpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, 32(%rdx,%rax,8)
    addq $8, %rax
    cmpq %rcx, %rax
    jl .Lp2_scale_vec

.Lp2_scale_scalar:
    cmpq %r13, %rax
    jge .Lp2_scale_done
.Lp2_scale_tail:
    vmovsd (%rdx,%rax,8), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vmovsd %xmm5, (%rdx,%rax,8)
    incq %rax
    cmpq %r13, %rax
    jl .Lp2_scale_tail
.Lp2_scale_done:

    # j loop over 0..nj
    xorl %r8d, %r8d        # j = 0

.Lp2_j_loop:
    cmpq %rbp, %r8
    jge .Lp2_next_i

    # broadcast tmp[i][j]
    vmovsd (%rsi,%r8,8), %xmm5   # tmp[i][j]
    vbroadcastsd %xmm5, %ymm5    # ymm5 = t

    # C row = r9 + j * nl*8
    movq %r8, %rax
    imulq %r15, %rax
    addq %r9, %rax        # rax = C_row

    # vector l loop
    xorl %ecx, %ecx        # l = 0
    # use rcx for vec count, but r13 = nl
    movq %r13, %r12        # save nl? Actually we already have r13 = nl, but rcx is used for vector count
    # We'll use different reg: use rbx? No, rbx is ni. Use rdx? D_row.
    # Let's use r11 as vector count store? Actually r11 is nj*8. We can use rcx.
    # We'll use: rcx as l, and compare with r13 (nl)
    xorl %ecx, %ecx
    # compute vec_elems again for nl - we have rcx? Actually we have the value in r13 & -4 but store it in r11? Let's just compute again.
    movq %r13, %r11
    andq $-4, %r11         # r11 = nl & -4

    cmpq %r11, %rcx
    jge .Lp2_j_scalar

.Lp2_j_vec:
    vmovupd (%rax,%rcx,8), %ymm6   # C[j][l:l+3]
    vmulpd %ymm5, %ymm6, %ymm6
    vmovupd (%rdx,%rcx,8), %ymm7   # D_row[l:l+3]
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx,%rcx,8)
    addq $4, %rcx
    cmpq %r11, %rcx
    jl .Lp2_j_vec

.Lp2_j_scalar:
    cmpq %r13, %rcx
    jge .Lp2_j_done

.Lp2_j_tail:
    vmovsd (%rax,%rcx,8), %xmm6
    vmulsd %xmm5, %xmm6, %xmm6
    vmovsd (%rdx,%rcx,8), %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%rdx,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .Lp2_j_tail

.Lp2_j_done:
    incq %r8
    jmp .Lp2_j_loop

.Lp2_next_i:
    incq %rdi
    jmp .Lp2_outer

.Lp2_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
