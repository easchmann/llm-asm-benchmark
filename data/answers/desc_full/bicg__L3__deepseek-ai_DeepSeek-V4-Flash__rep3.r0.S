    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, 
#           const double *p, const double *r)
#
# Register usage:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
#   stack arg (r) at 16(%rbp)

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12        # m
    mov     %rsi, %r13        # n
    mov     %rdx, %r14        # A
    mov     %rcx, %r15        # s
    mov     %r8,  %r10        # q
    mov     %r9,  %r11        # p
    mov     16(%rbp), %rbx    # r

    # ---------- Part 1: s[i] = sum_j A[j*m+i] * r[j] ----------
    xor     %rcx, %rcx        # i = 0
.Ls_i:
    cmp     %r12, %rcx
    jge     .Ls_done

    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator (scalar)
    xor     %rdx, %rdx         # j = 0
.Ls_j:
    cmp     %r13, %rdx
    jge     .Ls_store

    # A[j*m + i] = A[rdx*r12 + rcx]
    mov     %rdx, %rax
    imul    %r12, %rax
    add     %rcx, %rax
    vmovsd  (%r14,%rax,8), %xmm1

    # r[j] = r[rdx]
    vmovsd  (%rbx,%rdx,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0

    inc     %rdx
    jmp     .Ls_j

.Ls_store:
    vmovsd  %xmm0, (%r15,%rcx,8)  # s[i] = acc
    inc     %rcx
    jmp     .Ls_i

.Ls_done:

    # ---------- Part 2: q[j] = sum_i A[j*m+i] * p[i] ----------
    xor     %rcx, %rcx         # j = 0
.Lq_j:
    cmp     %r13, %rcx
    jge     .Lq_done

    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator
    xor     %rdx, %rdx         # i = 0
.Lq_i:
    cmp     %r12, %rdx
    jge     .Lq_store

    # A[j*m+i] = A[rcx*r12 + rdx]
    mov     %rcx, %rax
    imul    %r12, %rax
    add     %rdx, %rax
    vmovsd  (%r14,%rax,8), %xmm1

    # p[i] = p[rdx]
    vmovsd  (%r11,%rdx,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0

    inc     %rdx
    jmp     .Lq_i

.Lq_store:
    vmovsd  %xmm0, (%r10,%rcx,8)   # q[j] = acc
    inc     %rcx
    jmp     .Lq_j

.Lq_done:

    # Epilogue
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size bicg, .-bicg
