    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# System V AMD64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack+8 = r
bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq 16(%rsp), %r10    # load r pointer from stack (after 6 pushes + subq)
    # Note: original code had 8(%rsp) but after 6 pushes (48 bytes) + subq 8 = 56
    # so need 16(%rsp) to reach the argument

    # r10 = r pointer
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p

    # ------------------------------------------------------------
    # Part 1: compute s[] = A^T * r
    # Zero out s[0..m-1]
    movq %rdi, %r11        # r11 = m
    xorq %rax, %rax        # loop counter (use 64-bit)
    vxorpd %ymm0, %ymm0, %ymm0   # zero vector

.Lzero_s:
    cmpq %r11, %rax
    jge .Lzero_s_done
    leaq (%rcx,%rax,8), %r15      # address of s[rax]

    # Check if we can do a vector store of 4
    leaq 4(%rax), %rbx
    cmpq %r11, %rbx
    jg .Lzero_s_scalar
    vmovupd %ymm0, (%r15)
    addq $4, %rax
    jmp .Lzero_s
.Lzero_s_scalar:
    vmovsd %xmm0, (%r15)          # store scalar zero (low 64 bits of xmm0)
    incq %rax
    jmp .Lzero_s
.Lzero_s_done:

    # Outer loop over i = 0 .. n-1
    xorq %r11, %r11        # i = 0
.Ls_outer:
    cmpq %rsi, %r11
    jge .Ls_done

    # load r[i] and broadcast
    movsd (%r10,%r11,8), %xmm0    # r[i]
    vbroadcastsd %xmm0, %ymm0     # ymm0 = r[i] repeated 4x

    # compute row pointer = A + i*m
    movq %r11, %rax
    imulq %rdi, %rax              # rax = i*m
    leaq (%rdx,%rax,8), %r13      # r13 = A + i*m*8 (byte offset)

    # inner loop over j = 0 .. m-1 in steps of 4
    xorq %r12, %r12              # j = 0
.Ls_inner_vec:
    leaq 4(%r12), %rbx
    cmpq %rdi, %rbx
    jg .Ls_inner_rem

    # load 4 A values from row i, columns j..j+3
    vmovupd (%r13,%r12,8), %ymm1
    # load current s[j..j+3]
    vmovupd (%rcx,%r12,8), %ymm2
    # FMA: ymm2 = ymm1 * ymm0 + ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    # store back
    vmovupd %ymm2, (%rcx,%r12,8)
    addq $4, %r12
    jmp .Ls_inner_vec

.Ls_inner_rem:
    cmpq %rdi, %r12
    jge .Ls_inner_done
    # scalar tail
    movsd (%r13,%r12,8), %xmm1    # A[i*m + j]
    movsd (%rcx,%r12,8), %xmm2    # s[j]
    mulsd %xmm1, %xmm0            # A * r[i] (xmm0 has broadcasted r[i])
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rcx,%r12,8)
    incq %r12
    jmp .Ls_inner_rem
.Ls_inner_done:

    incq %r11
    jmp .Ls_outer
.Ls_done:

    # ------------------------------------------------------------
    # Part 2: compute q[] = A * p
    # Outer loop over i = 0 .. n-1
    xorq %r11, %r11              # i = 0
.Lq_outer:
    cmpq %rsi, %r11
    jge .Lq_done

    # row pointer = A + i*m
    movq %r11, %rax
    imulq %rdi, %rax
    leaq (%rdx,%rax,8), %r13      # r13 = A + i*m*8

    # vector accumulator = 0
    vxorpd %ymm3, %ymm3, %ymm3    # ymm3 = 0 (accumulator)

    # inner loop over j = 0 .. m-1 in steps of 4
    xorq %r12, %r12               # j = 0
.Lq_inner_vec:
    leaq 4(%r12), %rbx
    cmpq %rdi, %rbx
    jg .Lq_inner_rem

    # load A[i*m + j .. j+3] and p[j..j+3]
    vmovupd (%r13,%r12,8), %ymm1
    vmovupd (%r9,%r12,8), %ymm2
    # FMA accumulate
    vfmadd231pd %ymm1, %ymm2, %ymm3
    addq $4, %r12
    jmp .Lq_inner_vec

.Lq_inner_rem:
    cmpq %rdi, %r12
    jge .Lq_inner_done
    # scalar tail
    movsd (%r13,%r12,8), %xmm1    # A[i*m+j]
    movsd (%r9,%r12,8), %xmm2     # p[j]
    mulsd %xmm1, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3    # accumulate scalar into xmm3 (low part)
    incq %r12
    jmp .Lq_inner_rem
.Lq_inner_done:

    # horizontal sum of ymm3 (4 doubles) + possibly scalar in xmm3 low
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm3, %xmm4, %xmm3    # xmm3[0..1] = low + high (2 doubles)
    vhaddpd %xmm3, %xmm3, %xmm3   # horizontal add of two
    # now xmm3[0] = sum of all 4 vector lanes (plus scalar remainder already added)
    movsd %xmm3, (%r8,%r11,8)     # store q[i]

    incq %r11
    jmp .Lq_outer
.Lq_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
