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

    # Now stack offsets after 6 pushes: 48(%rsp) is first extra arg
    # Arguments from right to left on stack:
    #   A at 48(%rsp), B at 56, F at 64, C at 72, D at 80, G at 88
    #   Actually let's re-check:
    #   On entry, stack at 0 has return address, then:
    #   8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
    #   After 6 pushes: adjust by +48:
    #   A=56(%rsp), B=64(%rsp), F=72(%rsp), C=80(%rsp), D=88(%rsp), G=96(%rsp)

    # Save original arguments in callee-saved regs
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %rbx           # nm
    movq %r9, %rbp           # E

    # Load pointers from stack
    movq 56(%rsp), %r8       # A
    movq 64(%rsp), %r9       # B
    movq 72(%rsp), %r10      # F
    movq 80(%rsp), %r11      # C
    movq 88(%rsp), %r12      # D   (overwriting saved ni – store ni elsewhere)
    movq 96(%rsp), %r13      # G   (overwriting nj – we'll store them on stack)
    # Better: save ni,nj,nk,nl,nm,E on stack
    subq $64, %rsp            # allocate workspace to save arguments
    movq %rdi, 0(%rsp)        # ni
    movq %rsi, 8(%rsp)        # nj
    movq %rdx, 16(%rsp)       # nk
    movq %rcx, 24(%rsp)       # nl
    movq %rbx, 32(%rsp)       # nm
    movq %rbp, 40(%rsp)       # E
    movq 72(%rsp), %rax       # F   (stack arg)
    movq %rax, 48(%rsp)
    movq 80(%rsp), %rax
    movq %rax, 56(%rsp)       # C
    # D and G we can keep in regs or re-load later

    # Load all matrix pointers from original stack after our sub
    # Offsets relative to current rsp:
    #  (was 8(%rsp) on entry) now at 8+64=72? No, we did subq %rsp, so +64 offsets
    # Actually after subq $64, saved: original +8 becomes +72, +16 becomes +80...
    # Easier: just reload them fresh from the original stack using fixed rsp+offset
    # At this point rsp = original_rsp - 64
    # Original A at original_rsp+8 = rsp+72
    movq 72(%rsp), %rax      # A
    movq 80(%rsp), %rbx      # B
    movq 88(%rsp), %rcx      # F
    movq 96(%rsp), %rdx      # C
    movq 104(%rsp), %rsi     # D
    movq 112(%rsp), %rdi     # G

    # Store pointers in saved slots
    movq %rax, 56(%rsp)      # A
    movq %rbx, 64(%rsp)      # B
    movq %rcx, 72(%rsp)      # F
    movq %rdx, 80(%rsp)      # C
    movq %rsi, 88(%rsp)      # D
    movq %rdi, 96(%rsp)      # G

    # ---------- Step 1: E = A*B ----------
    # rdi=ni, rsi=nj, rdx=nk
    movq 0(%rsp), %rdi       # ni
    movq 8(%rsp), %rsi       # nj
    movq 16(%rsp), %rdx      # nk
    movq 40(%rsp), %r9       # E
    movq 56(%rsp), %rax      # A
    movq 64(%rsp), %rbx      # B
    call .Lgemm

    # ---------- Step 2: F = C*D ----------
    movq 8(%rsp), %rdi       # nj
    movq 24(%rsp), %rsi      # nl
    movq 32(%rsp), %rdx      # nm
    movq 48(%rsp), %r9       # F
    movq 80(%rsp), %rax      # C
    movq 88(%rsp), %rbx      # D
    call .Lgemm

    # ---------- Step 3: G = E*F ----------
    movq 0(%rsp), %rdi       # ni
    movq 24(%rsp), %rsi      # nl
    movq 8(%rsp), %rdx       # nj
    movq 96(%rsp), %r9       # G
    movq 40(%rsp), %rax      # E
    movq 48(%rsp), %rbx      # F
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
# .Lgemm: generic GEMM scalar version with AVX
# Inputs: rdi=p, rsi=q, rdx=r, r9=X, rax=Y, rbx=Z
# Computes X = Y*Z (each p x q, Y is p x r, Z is r x q)
# Uses: rbp=r (loop), r12=p, r13=q, r14=Z base, r15=Y base
# r8=row index i, rcx=col j, rdx=k
# NOTE: this routine clobbers caller-saved regs, but we call from mm3 with
#       caller-saved regs anyway.
.Lgemm:
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %r12          # p
    movq %rsi, %r13          # q
    movq %rdx, %rbp          # r
    movq %r9, %r14           # X
    movq %rax, %r15          # Y
    movq %rbx, %rdi          # Z

    xorl %r8d, %r8d          # i = 0
.Lrow:
    cmpq %r12, %r8
    jge .Lfinished

    # Zero out row i of X
    movq %r13, %rcx          # j=0
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9  # &X[i][0]
    xorl %r10d, %r10d        # vector offset counter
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

    # vector part j = 0 .. veclen-1
    xorl %ecx, %ecx
.Lj_vec:
    cmpq %r11, %rcx
    jge .Lj_tail
    # address of Z[k][j] = Z + (k*q + j)*8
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
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
