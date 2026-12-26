    .text
    .globl mm3
    .type mm3, @function

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # After 6 pushes, stack offset for the 7th arg (A) is 48+8 = 56(%rsp)
    # We'll copy all stack args to callee-saved registers / known stack slots
    # Original stack after pushes:
    #   A at 56(%rsp), B at 64, F at 72, C at 80, D at 88, G at 96

    # Save sizes in callee-saved
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %rbx           # nm
    movq %r9, %rbp           # E

    # Load pointers from stack into caller-saved regs (we'll soon store them)
    movq 56(%rsp), %rax      # A
    movq 64(%rsp), %rcx      # B
    movq 72(%rsp), %rdx      # F
    movq 80(%rsp), %rsi      # C
    movq 88(%rsp), %rdi      # D
    movq 96(%rsp), %r8       # G

    # Now save pointers into callee-saved or stack slots we can keep
    # We'll use r9 for A, r10 for B, r11 for F, but we need more – use stack
    subq $64, %rsp           # allocate 64 bytes for local vars
    # Now offsets shift by +64
    # Store sizes and pointers in local area
    movq %r12, 0(%rsp)       # ni
    movq %r13, 8(%rsp)       # nj
    movq %r14, 16(%rsp)      # nk
    movq %r15, 24(%rsp)      # nl
    movq %rbx, 32(%rsp)      # nm
    movq %rbp, 40(%rsp)      # E
    movq %rax, 48(%rsp)      # A
    movq %rcx, 56(%rsp)      # B
    # F, C, D, G still in regs: rdx=F, rsi=C, rdi=D, r8=G
    # store them too
    movq %rdx, 64(%rsp)      # F   (now at local+64)
    movq %rsi, 72(%rsp)      # C
    movq %rdi, 80(%rsp)      # D
    movq %r8, 88(%rsp)       # G

    # ---------- Step 1: E = A*B ----------
    movq 0(%rsp), %rdi       # p=ni
    movq 8(%rsp), %rsi       # q=nj
    movq 16(%rsp), %rdx      # r=nk
    movq 40(%rsp), %r9       # X=E
    movq 48(%rsp), %rax      # Y=A
    movq 56(%rsp), %rbx      # Z=B
    call .Lgemm

    # ---------- Step 2: F = C*D ----------
    movq 8(%rsp), %rdi       # p=nj
    movq 24(%rsp), %rsi      # q=nl
    movq 32(%rsp), %rdx      # r=nm
    movq 64(%rsp), %r9       # X=F
    movq 72(%rsp), %rax      # Y=C
    movq 80(%rsp), %rbx      # Z=D
    call .Lgemm

    # ---------- Step 3: G = E*F ----------
    movq 0(%rsp), %rdi       # p=ni
    movq 24(%rsp), %rsi      # q=nl
    movq 8(%rsp), %rdx       # r=nj
    movq 88(%rsp), %r9       # X=G
    movq 40(%rsp), %rax      # Y=E
    movq 64(%rsp), %rbx      # Z=F
    call .Lgemm

    vzeroupper
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# --------------------------------------------------------------
# .Lgemm: computes X = Y*Z
# Inputs: rdi=p, rsi=q, rdx=r, r9=X, rax=Y, rbx=Z
# Uses caller-saved regs, you must be careful that mm3 already saves callee-saved.
# This routine does NOT save/restore any regs but uses them freely.
.Lgemm:
    movq %rdi, %r12          # p
    movq %rsi, %r13          # q
    movq %rdx, %rbp          # r
    movq %r9, %r14           # X
    movq %rax, %r15          # Y
    movq %rbx, %rdi          # Z (destroy rdi, fine)

    xorl %r8d, %r8d          # i = 0
.Lrow:
    cmpq %r12, %r8
    jge .Lfinished

    # Zero row i of X
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9  # &X[i][0]
    xorl %r10d, %r10d        # j=0
    movq %r13, %r11
    andq $-4, %r11           # veclen

.Lzero_vec:
    cmpq %r11, %r10
    jge .Lzero_tail
    vxorps %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10,8)
    addq $4, %r10
    jmp .Lzero_vec
.Lzero_tail:
    cmpq %r13, %r10
    jge .Lzero_done
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r10,8)
    incq %r10
    jmp .Lzero_tail
.Lzero_done:

    # k loop
    xorl %edx, %edx          # k=0
.Lk:
    cmpq %rbp, %rdx
    jge .Lnext_row

    # broadcast Y[i][k]
    movq %r8, %rax
    imulq %rbp, %rax
    addq %rdx, %rax
    vbroadcastsd (%r15,%rax,8), %ymm0

    # vector part
    xorl %ecx, %ecx
.Lj_vec:
    cmpq %r11, %rcx
    jge .Lj_tail
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovupd (%rdi,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r9,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rcx,8)
    addq $4, %rcx
    jmp .Lj_vec

.Lj_tail:
    cmpq %r13, %rcx
    jge .Lk_done
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%rdi,%rax,8), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovsd (%r9,%rcx,8), %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rcx,8)
    incq %rcx
    jmp .Lj_tail

.Lk_done:
    incq %rdx
    jmp .Lk

.Lnext_row:
    incq %r8
    jmp .Lrow

.Lfinished:
    ret
