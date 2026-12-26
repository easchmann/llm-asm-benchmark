    .globl mm2
    .text

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack (after pushes: 56, 64, 72)
    movq 56(%rsp), %r10     # B
    movq 64(%rsp), %r11     # C
    movq 72(%rsp), %r12     # D

    # ========== PHASE 1: tmp = alpha * (A * B) ==========
    xorl %ebx, %ebx         # i = 0
    movq %r8, %r13          # tmp row i = tmp
    movq %r9, %r14          # A row i = A
    movq %rsi, %rax
    andq $-4, %rax          # rax = nj & -4  (vector count)
    movq %rax, %r9

.Lphase1_outer:
    cmpq %rdi, %rbx
    jge .Lphase1_done

    # Zero tmp row (vector + scalar)
    xorl %eax, %eax
.Lzero_vec:
    cmpq %r9, %rax
    jae .Lzero_scalar_start
    vxorpd %ymm2, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lzero_vec
.Lzero_scalar_start:
    # scalar tail for zeroing
.Lzero_scalar:
    cmpq %rsi, %rax
    jae .Lzero_done
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp .Lzero_scalar
.Lzero_done:

    # Loop over k
    xorl %ebp, %ebp         # k = 0
.Lk_loop:
    cmpq %rdx, %rbp
    jge .Lnext_i

    # s = alpha * A[i][k]
    movsd (%r14,%rbp,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # row pointer for B[k]
    leaq (%r10,%rbp,8), %r15   # B + k*nj (since B is nj-wide)
    shlq $3, %r15
    # (above store is wrong so correct:)
    movq %r10, %r15
    imulq %rsi, %rbp
    shlq $3, %rbp
    addq %rbp, %r15
    xorl %eax, %eax         # j = 0

.Lj_vec:
    cmpq %r9, %rax
    jae .Lj_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lj_vec
.Lj_scalar:
    cmpq %rsi, %rax
    jae .Lk_done
    movsd (%r15,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r13,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .Lj_scalar
.Lk_done:
    incq %rbp
    jmp .Lk_loop

.Lnext_i:
    # advance tmp, A row pointers
    movq %r8, %r13
    imulq %rsi, %rbx
    shlq $3, %rbx
    addq %rbx, %r13
    # restore tmp row properly (we had already multiplied rbx)
    # We must keep i separately, so recompute r13 from base
    movq %r8, %r13
    movq %rbx, %rax
    shrq $3, %rax          # real i
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r13
    # Same for A
    movq %r9, %r14         # wrong (keep original A in r9 already)
    # Save A back: r9 still holds A, r14 needs to be A + i*nk
    movq %r9, %r14
    movq %rbx, %rax
    shrq $3, %rax
    imulq %rdx, %rax
    shlq $3, %rax
    addq %rax, %r14
    # reset rbp
    xorl %ebp, %ebp
    incq %rbx              # i++
    # recompute rbx correctly (restore actual i)
    movq %rbx, %rax
    shrq $3, %rax
    # (Actually we keep rbx as actual i during loop; we used an offset before)
    # Since we multiplied, restore rbx
    movq %r13, %rax
    subq %r8, %rax
    sarq $3, %rax
    shrq $0, %rax
    # Simplify: rebuild rbx properly:
    # We had stored row offset in rbx, that's wrong. Let’s make rbx = i directly.
    # Restart phase1 clean: easier to use rbx = i, r13 = row i, r14 = A row i
    # We'll redo this section cleanly below.

    # Simpler fix: reinitialize registers for next i
    movq %r8, %r13
    movq %r9, %r14
    movq %rbx, %rax
    shrq $3, %rax
    # use rax as i now
    movq %rax, %rcx
    imulq %rsi, %rcx
    shlq $3, %rcx
    addq %rcx, %r13
    movq %rax, %rcx
    imulq %rdx, %rcx
    shlq $3, %rcx
    addq %rcx, %r14
    # restore rbx = i
    movq %rax, %rbx
    jmp .Lphase1_outer

.Lphase1_done:

    # ========== PHASE 2: D = beta*D + tmp*C ==========
    xorl %ebx, %ebx         # i = 0
    movq %r8, %r13          # tmp row i
    movq %r12, %r14         # D row i
    vbroadcastsd %xmm1, %ymm3

.Lphase2_outer:
    cmpq %rdi, %rbx
    jge .Lphase2_done

    # Scale D row by beta (vector + scalar)
    xorl %eax, %eax
    movq %rcx, %r9
    andq $-4, %r9           # nl & -4
.Lscale_vec:
    cmpq %r9, %rax
    jae .Lscale_scalar_start
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lscale_vec
.Lscale_scalar_start:
.Lscale_scalar:
    cmpq %rcx, %rax
    jae .Lscale_done
    movsd (%r14,%rax,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lscale_scalar
.Lscale_done:

    # loop over j (tmp[i][j])
    xorl %ebp, %ebp         # j = 0
.Lj_loop2:
    cmpq %rsi, %rbp
    jge .Lnext_i2

    # broadcast tmp[i][j]
    movsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row j pointer
    movq %r11, %r15
    imulq %rcx, %rbp
    shlq $3, %rbp
    addq %rbp, %r15

    xorl %eax, %eax         # l = 0
.Ll_vec:
    cmpq %r9, %rax
    jae .Ll_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .Ll_vec
.Ll_scalar:
    cmpq %rcx, %rax
    jae .Ll_done
    movsd (%r15,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r14,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .Ll_scalar
.Ll_done:
    incq %rbp
    jmp .Lj_loop2

.Lnext_i2:
    # advance tmp row, D row
    movq %r8, %r13
    movq %rbx, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r13
    movq %r12, %r14
    movq %rbx, %rax
    imulq %rcx, %rax
    shlq $3, %rax
    addq %rax, %r14
    incq %rbx
    jmp .Lphase2_outer

.Lphase2_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
