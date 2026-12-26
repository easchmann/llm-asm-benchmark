    .text
    .globl trmm

trmm:
    pushq %rbx
    pushq %r12

    # Save n for later
    movq %rsi, %r12

    # Broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4  (number of elements for vector loop)
    movq %rsi, %r12
    andq $-4, %r12

    # row i = 0
    xorl %r9d, %r9d          # i = 0

.Lrow_loop:
    cmpq %r9, %rdi           # if i >= m, done
    jge .Ldone

    # r8 = B + 8*n*i
    movq %rcx, %r8
    imulq %r9, %rsi          # n*i
    shlq $3, %rsi            # 8*n*i
    addq %rsi, %r8
    movq %r12, %rsi          # restore n? no, keep rsi for n later

    # k = i+1
    leaq 1(%r9), %r11

.Lk_loop:
    cmpq %r11, %rdi
    jle .Lscale_row

    # rax = &A[k][i]
    movq %rdx, %rax          # A
    imulq %r11, %r9          # unused
    movq %rdx, %rax
    imulq %rdx, %r9          # wrong; we'll compute properly below

    # Let's set: rax = A + (k*m + i)*8
    movq %rdx, %rax
    imulq %r11, %r9          # r9 currently i, but we need to spare it
    # Actually r9 is the row index i; we keep it across inner loops.
    # So compute separately into rax:
    movq %rdx, %rax
    imulq %r11, %r9          # this corrupts i! Fix: use a temp
    # So we'll use r10 as temp later. Instead:
    movq %rdx, %rax          
    movq %r11, %r10
    imulq %rdi, %r10          # k*m
    addq %r9, %r10            # +i
    leaq (%rdx,%r10,8), %rax  # &A[k][i]

    # Broadcast A[k][i]
    vbroadcastsd (%rax), %ymm2

    # r10 = B_row_k = B + 8*n*k
    movq %rcx, %r10
    movq %r12, %rsi          # save n? Actually we know r12 is n&~3, but need original n:
    # n was saved? We must keep original n in a register. Recover:
    # For simplicity, let's use r12 for original n from now on; but we already used r12 for vector count.
    # Fix plan: Keep n in rbp (but rbp is callee-saved too). Use r13? We didn't push.
    # Better: Save n in rbx? but rbx used for j.
    # Let's allocate r13 as original n.

    # This is getting messy — will restart with better register allocation.

    # Registers:
    # rdi=m, rsi=n (we'll keep rsi as n throughout)
    # rdx=A, rcx=B
    # rbx = j
    # r12 = n & -4
    # r13 = i
    # r14 = k
    # r15 = temp

    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13          # m (but we need m in rdi)
    movq %rsi, %r14          # n (keep original n)
    andq $-4, %r14           # r14 = n&~3

.Lrow_loop:
    cmpq %r13, %rdi
    jge .Ldone

    # r8 = B + 8*n*i
    movq %rcx, %r8
    movq %rdi, %r15
    imulq %rsi, %r15          # n*i
    leaq (%r8,%r15,8), %r8

    # k = i+1
    movq %rdi, %r9
    incq %r9

.Lk_loop:
    cmpq %rdi, %r9
    jge .Lscale_row

    # broadcast A[k][i]
    movq %rdx, %rax
    movq %r9, %r10
    imulq %rdi, %r10
    addq %rdi, %r10           # k*m+i
    vbroadcastsd (%rdx,%r10,8), %ymm2

    # r10 = B + 8*n*k   (k is r9)
    movq %rcx, %r10
    movq %r9, %r11
    imulq %rsi, %r11          # n*k
    leaq (%rcx,%r11,8), %r10

    # vector update for j=0..r14-1 step 4
    xorl %ebx, %ebx
.Lj_vec:
    cmpq %r14, %rbx
    jge .Lj_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    jmp .Lj_vec

.Lj_scalar:
    cmpq %rsi, %rbx
    jge .Lnext_k

    vmovsd (%r8,%rbx,8), %xmm3
    vmovsd (%r10,%rbx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    jmp .Lj_scalar

.Lnext_k:
    incq %r9
    jmp .Lk_loop

.Lscale_row:
    # multiply entire row i by alpha (ymm0)
    xorl %ebx, %ebx
.Lscale_vec:
    cmpq %r14, %rbx
    jge .Lscale_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    jmp .Lscale_vec

.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lrow_done

    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    jmp .Lscale_scalar

.Lrow_done:
    incq %rdi          # i++
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
