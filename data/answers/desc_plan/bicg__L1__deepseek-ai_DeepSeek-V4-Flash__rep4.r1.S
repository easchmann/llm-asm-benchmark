.globl bicg
.text

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack 8(%rsp)=r

bicg:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters
    movq %rdi, %r12            # r12 = m
    movq %rsi, %r13            # r13 = n
    movq %rdx, %r15            # r15 = A
    movq %rcx, %rbx            # rbx = s
    movq %r8,  %r14            # r14 = q
    movq %r9,  %r11            # r11 = p

    # r pointer is on stack at entry at 8(%rsp). After 5 pushes, it's at 48(%rsp).
    movq 48(%rsp), %r10        # r10 = r

    # ---- Zero s array (m doubles) ----
    xorps %xmm0, %xmm0
    xorl %eax, %eax            # j = 0
.Lzero_loop:
    cmpq %r12, %rax
    jge .Lzero_done
    movupd %xmm0, (%rbx,%rax,8)
    addq $2, %rax
    jmp .Lzero_loop
.Lzero_done:
    # If m is odd, handle last element
    testb $1, %r12b
    jz .Lzero_finished
    movq $0, (%rbx,%r12,8)     # This writes at index m, which is one past!
    # Fix: write at index m-1
    movq %r12, %rax
    decq %rax
    movq $0, (%rbx,%rax,8)
.Lzero_finished:

    # ---- Outer loop over rows i=0..n-1 ----
    xorl %r8d, %r8d            # i = 0
.Lrow_loop:
    cmpq %r13, %r8
    jge .Lrow_done

    # row_base = A + i*m*8
    movq %r8, %rax
    imulq %r12, %rax           # rax = i*m
    leaq (%r15,%rax,8), %r9    # r9 = row_base

    # broadcast r[i]
    movsd (%r10,%r8,8), %xmm6
    movddup %xmm6, %xmm6       # xmm6 = [r[i], r[i]]

    # q_accum = 0
    xorps %xmm0, %xmm0

    # j = 0
    xorl %edi, %edi

.Lcol_loop:
    # while j+1 < m, process 2 at a time
    movq %r12, %rax
    subq %rdi, %rax            # remaining = m - j
    cmpq $2, %rax
    jl .Lcol_odd

    # Two elements at positions j, j+1
    movupd (%r9,%rdi,8), %xmm1 # A[i][j], A[i][j+1]
    movupd (%r11,%rdi,8), %xmm2 # p[j], p[j+1]
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0         # q_accum += ...

    # s[j], s[j+1] += r[i] * A[i][j], A[i][j+1]
    movupd (%r9,%rdi,8), %xmm3
    mulpd %xmm6, %xmm3
    movupd (%rbx,%rdi,8), %xmm4
    addpd %xmm3, %xmm4
    movupd %xmm4, (%rbx,%rdi,8)

    addq $2, %rdi
    jmp .Lcol_loop

.Lcol_odd:
    # Handle one remaining element if any
    movq %r12, %rax
    subq %rdi, %rax
    testq %rax, %rax
    jz .Lcol_done

    # one element
    movsd (%r9,%rdi,8), %xmm1
    movsd (%r11,%rdi,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0         # q_accum += ...

    movsd (%r9,%rdi,8), %xmm3
    mulsd %xmm6, %xmm3
    movsd (%rbx,%rdi,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rbx,%rdi,8)

.Lcol_done:
    # Horizontal sum of q_accum (low 64 bits contain partial sum we need)
    haddpd %xmm0, %xmm0        # now low 64 = sum of both lanes
    movsd %xmm0, (%r14,%r8,8)  # q[i] = sum

    incq %r8
    jmp .Lrow_loop

.Lrow_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
