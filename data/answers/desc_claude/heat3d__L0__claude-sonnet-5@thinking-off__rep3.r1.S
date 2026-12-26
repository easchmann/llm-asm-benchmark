# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64: tsteps=rdi, n=rsi, A=rdx, B=rcx
#
# AT(X,i,j,k) = X[((i*n+j)*n+k)]
#
# for t in [0,tsteps):
#   compute B from A (interior points)
#   compute A from B (interior points)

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
# Register plan for the body (all callee-saved regs preserved on entry/exit):
#   r14 = src, r15 = dst, rbx = n, r12 = n*n
#   rbp = i (outer loop var, 1..n-2)
#   r8  = j (middle loop var, 1..n-2)
#   rax = k (inner loop var, 1..n-2)
#   r13 = upper bound = n-1 (exclusive), used for i, j, and k loops
#   r9  = center row ptr (k=0 base)
#   r10 = i-1 row ptr, r11 = i+1 row ptr
#   rcx = j-1 row ptr, rdx = j+1 row ptr
#   rsi = dst row ptr (k=0 base), reassigned from the incoming arg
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

    mov     %rbx, %r13
    sub     $1, %r13          # bound = n-1 (exclusive upper for i,j,k loops)

    mov     $1, %rbp          # i = 1

.Li_loop:
    cmp     %r13, %rbp
    jge     .Li_done

    mov     $1, %r8           # j = 1

.Lj_loop:
    cmp     %r13, %r8
    jge     .Lj_done

    # base = (i*n + j)*n
    mov     %rbp, %rax
    imul    %rbx, %rax        # i*n
    add     %r8, %rax         # i*n + j
    imul    %rbx, %rax        # (i*n+j)*n

    lea     (%r14,%rax,8), %r9      # center row ptr
    mov     %r12, %r10
    neg     %r10
    lea     (%r9,%r10,8), %r10      # i-1 row ptr
    lea     (%r9,%r12,8), %r11      # i+1 row ptr

    lea     (%r15,%rax,8), %rsi     # dst row ptr (k=0)

    mov     %rbx, %rcx
    neg     %rcx
    lea     (%r9,%rcx,8), %rcx      # j-1 row ptr
    lea     (%r9,%rbx,8), %rdx      # j+1 row ptr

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

    vmovsd  .Lconst_2(%rip), %xmm9
    vmovsd  .Lconst_0125(%rip), %xmm8

    vaddsd  %xmm2, %xmm1, %xmm10
    vmulsd  %xmm9, %xmm0, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10      # (i-1 + i+1 - 2*center)

    vaddsd  %xmm4, %xmm3, %xmm12
    vsubsd  %xmm11, %xmm12, %xmm12      # (j-1 + j+1 - 2*center)

    vaddsd  %xmm6, %xmm5, %xmm13
    vsubsd  %xmm11, %xmm13, %xmm13      # (k-1 + k+1 - 2*center)

    vaddsd  %xmm12, %xmm10, %xmm10
    vaddsd  %xmm13, %xmm10, %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10       # * 0.125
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
.Lconst_2:
    .double 2.0
