# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64: tsteps=rdi, n=rsi, A=rdx, B=rcx
#
# AT(X,i,j,k) = X[((i*n+j)*n+k)]

.globl heat3d
.text
.p2align 4
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmp     $3, %rsi
    jl      .Ldone_all

    mov     %rdi, %r15      # r15 = tsteps counter
    test    %r15, %r15
    jle     .Ldone_all

    mov     %rsi, %r14      # r14 = n
    mov     %rdx, %r12      # r12 = A ptr
    mov     %rcx, %r13      # r13 = B ptr

.Lstep_loop:
    test    %r15, %r15
    jle     .Ldone_all

    mov     %r12, %rdi      # src = A
    mov     %r13, %rsi      # dst = B
    mov     %r14, %rdx      # n
    call    heat3d_pass
    dec     %r15
    jle     .Ldone_all

    mov     %r13, %rdi      # src = B
    mov     %r12, %rsi      # dst = A
    mov     %r14, %rdx      # n
    call    heat3d_pass
    dec     %r15
    jmp     .Lstep_loop

.Ldone_all:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# ---------------------------------------------------------------
# heat3d_pass(src=rdi, dst=rsi, n=rdx): one sweep over interior points.
#
# Register plan:
#   r14 = src, r15 = dst, rbx = n, r12 = n*n (element units)
#   rbp = i (1..n-2), r8 = j (1..n-2), rax = k (1..n-2) then base
#   r13 = bound = n-1 (exclusive upper bound for i,j,k)
#   r9  = src center row ptr (byte addr of element k=0 in this (i,j) row)
#   r10 = src i-1 row ptr, r11 = src i+1 row ptr
#   rcx = src j-1 row ptr, rdx2(=use r_?) need another reg for j+1 and dst ptr
# We need 6 distinct address registers for the k loop (center,i-1,i+1,j-1,j+1,dst)
# plus rax for k index. Available integer regs: rax,rbx,rcx,rdx,rsi,rdi,
# r8,r9,r10,r11,r12,r13,r14,r15,rbp (rsp reserved).
# Assign inside j-loop (after rbx=n, r12=n2, r13=bound, r14=src, r15=dst, rbp=i are fixed):
#   r8 = j (loop var, still needed after to increment) -> keep
#   r9  = center row ptr
#   r10 = i-1 row ptr
#   r11 = i+1 row ptr
#   rcx = j-1 row ptr
#   rdx = j+1 row ptr
#   rsi = dst row ptr   <-- but rsi is also "dst" base register (r15 holds dst now, so rsi free)
#   rax = k loop counter / scratch for base computation first
# ---------------------------------------------------------------
.p2align 4
heat3d_pass:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14        # src
    mov     %rsi, %r15        # dst
    mov     %rdx, %rbx        # n

    mov     %rbx, %r12
    imul    %rbx, %r12        # n2 = n*n

    lea     -1(%rbx), %r13    # bound = n-1 (exclusive upper for i,j,k loops)

    mov     $1, %rbp          # i = 1

.Li_loop:
    cmp     %r13, %rbp
    jge     .Li_done

    mov     $1, %r8           # j = 1

.Lj_loop:
    cmp     %r13, %r8
    jge     .Lj_done

    # base = (i*n + j)*n   (element index of k=0 for this i,j)
    mov     %rbp, %rax
    imul    %rbx, %rax        # i*n
    add     %r8, %rax         # i*n + j
    imul    %rbx, %rax        # (i*n+j)*n

    lea     (%r14,%rax,8), %r9      # center row ptr (src)
    lea     (%r9,%r12,8), %r11      # i+1 row ptr (src)
    mov     %r12, %r10
    neg     %r10
    lea     (%r9,%r10,8), %r10      # i-1 row ptr (src)

    lea     (%r9,%rbx,8), %rdx      # j+1 row ptr (src)
    mov     %rbx, %rcx
    neg     %rcx
    lea     (%r9,%rcx,8), %rcx      # j-1 row ptr (src)

    lea     (%r15,%rax,8), %rsi     # dst row ptr (k=0)

    mov     $1, %rax          # k = 1

.Lk_loop:
    cmp     %r13, %rax
    jge     .Lk_done

    vmovsd  (%r9,%rax,8), %xmm0        # center
    vmovsd  (%r10,%rax,8), %xmm1       # i-1
    vmovsd  (%r11,%rax,8), %xmm2       # i+1
    vmovsd  (%rcx,%rax,8), %xmm3       # j-1
    vmovsd  (%rdx,%rax,8), %xmm4       # j+1
    vmovsd  -8(%r9,%rax,8), %xmm5      # k-1
    vmovsd  8(%r9,%rax,8), %xmm6       # k+1

    vaddsd  %xmm0, %xmm0, %xmm7        # 2*center

    vaddsd  %xmm2, %xmm1, %xmm10
    vsubsd  %xmm7, %xmm10, %xmm10       # (i-1 + i+1 - 2*center)

    vaddsd  %xmm4, %xmm3, %xmm11
    vsubsd  %xmm7, %xmm11, %xmm11       # (j-1 + j+1 - 2*center)

    vaddsd  %xmm6, %xmm5, %xmm12
    vsubsd  %xmm7, %xmm12, %xmm12       # (k-1 + k+1 - 2*center)

    vaddsd  %xmm11, %xmm10, %xmm10
    vaddsd  %xmm12, %xmm10, %xmm10
    vmulsd  .Lconst_0125(%rip), %xmm10, %xmm10   # * 0.125
    vaddsd  %xmm0, %xmm10, %xmm10       # + center

    vmovsd  %xmm10, (%rsi,%rax,8)

    inc     %rax
    jmp     .Lk_loop

.Lk_done:
    inc     %r8
    jmp     .Lj_loop

.Lj_done:
    inc     %rbp
    jmp     .Li_loop

.Li_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.section .rodata
.align 8
.Lconst_0125:
    .double 0.125
