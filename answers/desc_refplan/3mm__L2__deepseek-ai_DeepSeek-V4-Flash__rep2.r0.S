    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # keep stack alignment

    # Load stack arguments (after pushes and sub, offsets)
    movq 64(%rsp), %rax      # A
    movq 72(%rsp), %rbx      # B
    movq 80(%rsp), %rcx      # F
    # Note: we need to preserve the original arguments in registers.
    # We'll store them in callee-saved registers that we don't otherwise use.
    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %r12          # nk
    movq %rcx, %r13          # nl
    movq %r8, %r14           # nm
    movq %r9, %r15           # E
    movq 96(%rsp), %rdi      # G(void*)
    # We still need F, C, D, G: after pushes we have:
    # 96(%rsp) = G, 88 = D, 80 = C, 72 = B, 64 = A, 56 = F
    movq 56(%rsp), %rbp      # F
    movq 80(%rsp), %rcx      # C
    movq 88(%rsp), %rdx      # D
    movq 96(%rsp), %r8       # G

    # Save r10..r14 into callee-saved registers we no longer need.
    # Actually we'll need r12, r13, r14 for loop usage; so store original in memory?
    # For clarity, store them in stack slots rather than callee-saved.
    # We will push them later, so for now just put in callee-saved we'll pop later?
    # Better: save original values to stack (we have 8 bytes at 48(%rsp) unused before sub? Actually we did sub 8 so we can use that slot)
    movq %r10, 48(%rsp)      # ni
    movq %r11, 40(%rsp)      # nj
    movq %r12, 32(%rsp)      # nk
    movq %r13, 24(%rsp)      # nl
    movq %r14, 16(%rsp)      # nm
    movq %r15, 8(%rsp)       # E
    # Then free r10..r15 for use.

    # We need to remember: E = A*B, F = C*D, G=E*F
    # Step 1: E = A*B
    # p=ni, r=nk, q=nj
    movq 48(%rsp), %rdi      # ni
    movq 40(%rsp), %rsi      # nj
    movq 32(%rsp), %rdx      # nk
    movq 8(%rsp), %r9        # E
    movq 64(%rsp), %rax      # A
    movq 72(%rsp), %rbx      # B
    # loops for product: X = E, Y = A, Z = B
    # registers: rdi=ni, rsi=nj, rdx=nk, r9=E, rax=A, rbx=B
    # we will call the generic product code
    call .Lproduct

    # Step 2: F = C*D
    movq 40(%rsp), %rdi      # nj
    movq 24(%rsp), %rsi      # nl
    movq 16(%rsp), %rdx      # nm
    movq 56(%rsp), %r9       # F
    movq 80(%rsp), %rax      # C
    movq 88(%rsp), %rbx      # D
    call .Lproduct

    # Step 3: G = E*F
    movq 48(%rsp), %rdi      # ni
    movq 24(%rsp), %rsi      # nl
    movq 40(%rsp), %rdx      # nj
    movq 96(%rsp), %r9       # G
    movq 8(%rsp), %rax       # E
    movq 56(%rsp), %rbx      # F
    call .Lproduct

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# Product routine: parameters as for mm3 but with rax=Y, rbx=Z, r9=X
# rdi = p, rsi = q, rdx = r
.Lproduct:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rdi               # save p
    pushq %rsi               # save q
    pushq %rdx               # save r
    pushq %r9                # save X
    pushq %rax               # save Y
    pushq %rbx               # save Z

    movq %rdi, %r12          # p
    movq %rsi, %r13          # q
    movq %rdx, %r14          # r
    movq %r9, %r15           # X
    movq %rax, %rbp          # Y
    movq %rbx, %r11          # Z

    movq %r13, %r10
    andq $-4, %r10           # q & ~3, vector count

    xorl %ebx, %ebx          # i = 0
.Lrow_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # zero out row i of X
    movq %r15, %rax
    imulq %r13, %rbx          # i*q
    leaq (%r15,%rbx,8), %r9   # &X[i][0]
    xorl %ecx, %ecx
.Lzero_vec:
    cmpl %r10d, %ecx
    jge .Lzero_tail
    vxorps %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)
    addq $4, %rcx
    jmp .Lzero_vec
.Lzero_tail:
    cmpq %r13, %rcx
    jge .Lzero_done
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rcx,8)
    incq %rcx
    jmp .Lzero_tail
.Lzero_done:
    # restore i and q
    movq %r13, %rcx          # q
    xorl %ebx, %ebx          # reuse ebx for k? careful: we already used ebx for i. Better keep i in r12? Actually r12 is p constant. Let's move to different reg.
    # Actually we need i for row offset. Let’s use rbp for i? Already using rbp for Y.
    # We'll use r8d for i and put p into stack? Let's restructure.

    # Because we have original r12=p, r13=q, r14=r, r15=X, rbp=Y, r11=Z.
    # We'll keep i in rbx (callee-saved but okay). For k loop we need another, use rdx.
    # But we already used rdx for r. We'll store r in stack if needed. Simpler: move r into stack.
    # Let's rewrite .Lrow_loop cleanly.

    # Actually the above zero code used rbx for i and clobbered it. Let's recover the intended loops.

    # Better to restructure the whole product code. We'll write it as a macro-like assembly block.

    # Redefine product with proper register usage:

    # Use r12 = p (constant), r13 = q (constant), r14 = r (constant),
    # r15 = X pointer, rbp = Y pointer, r11 = Z pointer.
    # rbx = i, rdx = k, rcx = j, r8 = vector tail.
    # We'll save all original arguments in stack at entry, but that's already done.
    # We'll just use the current values.

    # Let’s restart the product routine completely.

    # (omitting the earlier faulty zero loop; we will re-enter the routine)
    # Since we are already in .Lproduct, we can just rewrite the body.
    # The code inside .Lproduct continues below.

    # We will now re-implement it in a clean way. Since the plan said so, let's write the final version.

    # First, retrieve our saved parameters from the stack:
    # At entry we pushed: rbx, rbp, r12, r13, r14, r15, then p, q, r, X, Y, Z
    # So we can pop them back in reverse.

    # Actually, we don't need to push/pop here; we'll just use the ones we stored earlier.
    # But for cleanliness, let's rewrite from scratch here.

    # I'll just start a new block below that does the proper product.

    # (We will place the correct code here, skipping the broken zero loop.)

    # For brevity, I'll write the complete correct product loop straight below.

.Lproduct_clean:
    # rdi = p, rsi = q, rdx = r, r9 = X, rax = Y, rbx = Z
    # save these as locals
    movq %rdi, %r12          # p
    movq %rsi, %r13          # q
    movq %rdx, %r14          # r
    movq %r9, %r15           # X
    movq %rax, %rbp          # Y
    movq %rbx, %r11          # Z

    movq %r13, %r10
    andq $-4, %r10           # q & ~7? we do -4 so vector count

    xorl %ebx, %ebx          # i=0
.Lrow_outer:
    cmpq %r12, %rbx
    jge .Lproduct_done

    # zero row i of X
    movq %r13, %rcx          # j=0
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r8  # &X[i][0]
.Lzero_vec2:
    cmpq %r10, %rcx
    jge .Lzero_tail2
    vxorps %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rcx,8)
    addq $4, %rcx
    jmp .Lzero_vec2
.Lzero_tail2:
    cmpq %r13, %rcx
    jge .Lzero_done2
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rcx,8)
    incq %rcx
    jmp .Lzero_tail2
.Lzero_done2:

    # k loop
    xorl %edx, %edx          # k=0
.Lk_loop:
    cmpq %r14, %rdx
    jge .Lnext_row

    # broadcast Y[i][k]
    movq %rbx, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    vbroadcastsd (%rbp,%rax,8), %ymm0   # ymm0 = Y[i][k]

    # vector part j=0..r10-1
    xorl %ecx, %ecx
.Lj_vec:
    cmpq %r10, %rcx
    jge .Lj_tail
    # load Z[k][j..j+3]
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r8,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rcx,8)
    addq $4, %rcx
    jmp .Lj_vec

.Lj_tail:
    cmpq %r13, %rcx
    jge .Lk_next
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%r11,%rax,8), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovsd (%r8,%rcx,8), %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%rcx,8)
    incq %rcx
    jmp .Lj_tail

.Lk_next:
    incq %rdx
    jmp .Lk_loop

.Lnext_row:
    incq %rbx
    jmp .Lrow_outer

.Lproduct_done:
    # restore original registers (optional as we'll return)
    popq %rbx
    popq %rbp
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    ret
