# heat3d: 3D heat stencil, x86-64 SysV, GNU as (AT&T), AVX.
#   void heat3d(long tsteps, long n, double *A, double *B);
#
# Per interior point (i,j,k), with c = A[i][j][k]:
#   B = c + 0.125*((xp-2c)+xm + (yp-2c)+ym + (zp-2c)+zm)
# Sweeps alternate A->B, B->A for 2*tsteps total, so the result ends in A.
#
# Register map (inside the sweep):
#   r12 = src base, r13 = dst base
#   r14 = n-1 (loop bound), r15 = s = 8*n (row stride in bytes)
#   rbp = p = 8*n*n (plane stride in bytes)
#   r8  = i, r9 = j
#   r10 = q = 8*(k+1) (k-loop byte index, offset by one element)
#   rdi = s-32 (vector loop bound)
#   rax = src row (k=0), rbx = dst row (k=0)
#   rcx = src row - p, rdx = src row + p
#   rsi = src row - s, r11 = src row + s
#   ymm5/xmm5 = 0.125
# Remaining sweep count lives on the stack.

        .text
        .globl  heat3d
        .type   heat3d, @function

heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdx, %r12                  # src = A
        mov     %rcx, %r13                  # dst = B

        lea     (%rdi,%rdi), %rax           # 2*tsteps sweeps
        push    %rax                        # counter at (%rsp)

        lea     -1(%rsi), %r14              # n-1
        lea     (,%rsi,8), %r15             # s = 8n
        mov     %r15, %rbp
        imul    %rsi, %rbp                  # p = s*n = 8n^2
        lea     -32(%r15), %rdi             # s-32 (vector bound)

        vbroadcastsd .Lc_eighth(%rip), %ymm5

.Lsweep:
        cmpq    $0, (%rsp)
        je      .Lend
        subq    $1, (%rsp)

        mov     $1, %r8                     # i = 1
.Li:
        cmp     %r14, %r8
        jge     .Lidone
        mov     $1, %r9                     # j = 1
.Lj:
        cmp     %r14, %r9
        jge     .Ljdone

        # R = i*p + j*s  (byte offset of element (i,j,0))
        mov     %r8, %rax
        imul    %rbp, %rax
        mov     %r9, %rcx
        imul    %r15, %rcx
        add     %rcx, %rax                  # rax = R

        lea     (%r13,%rax), %rbx           # dst row
        add     %r12, %rax                  # src row (rax)

        mov     %rax, %rcx
        sub     %rbp, %rcx                  # src row - p  (i-1)
        lea     (%rax,%rbp), %rdx           # src row + p  (i+1)
        mov     %rax, %rsi
        sub     %r15, %rsi                  # src row - s  (j-1)
        lea     (%rax,%r15), %r11           # src row + s  (j+1)

        mov     $16, %r10                   # q = 8*(k+1), k = 1

# ---- vector loop: 4 k-values per iteration ----
.Lvec:
        cmp     %rdi, %r10
        jg      .Lvdone

        vmovupd -8(%rax,%r10), %ymm0        # c
        vaddpd  %ymm0, %ymm0, %ymm1         # 2c

        vmovupd -8(%rdx,%r10), %ymm2        # xp
        vsubpd  %ymm1, %ymm2, %ymm2         # xp - 2c
        vaddpd  -8(%rcx,%r10), %ymm2, %ymm2 # + xm

        vmovupd -8(%r11,%r10), %ymm3        # yp
        vsubpd  %ymm1, %ymm3, %ymm3         # yp - 2c
        vaddpd  -8(%rsi,%r10), %ymm3, %ymm3 # + ym

        vmovupd 0(%rax,%r10), %ymm4         # zp (k+1)
        vsubpd  %ymm1, %ymm4, %ymm4         # zp - 2c
        vaddpd  -16(%rax,%r10), %ymm4, %ymm4 # + zm (k-1)

        vaddpd  %ymm3, %ymm2, %ymm2         # X + Y
        vaddpd  %ymm4, %ymm2, %ymm2         # + Z
        vmulpd  %ymm5, %ymm2, %ymm2         # *0.125
        vaddpd  %ymm0, %ymm2, %ymm2         # + c

        vmovupd %ymm2, -8(%rbx,%r10)
        add     $32, %r10
        jmp     .Lvec
.Lvdone:

# ---- scalar tail ----
.Lsc:
        cmp     %r15, %r10                  # while q < s  (k <= n-2)
        jge     .Lsdone

        vmovsd  -8(%rax,%r10), %xmm0        # c
        vaddsd  %xmm0, %xmm0, %xmm1         # 2c

        vmovsd  -8(%rdx,%r10), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  -8(%rcx,%r10), %xmm2, %xmm2

        vmovsd  -8(%r11,%r10), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  -8(%rsi,%r10), %xmm3, %xmm3

        vmovsd  0(%rax,%r10), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -16(%rax,%r10), %xmm4, %xmm4

        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm5, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2

        vmovsd  %xmm2, -8(%rbx,%r10)
        add     $8, %r10
        jmp     .Lsc
.Lsdone:

        inc     %r9
        jmp     .Lj
.Ljdone:
        inc     %r8
        jmp     .Li
.Lidone:

        xchg    %r12, %r13                  # swap src/dst
        jmp     .Lsweep

.Lend:
        add     $8, %rsp                    # drop counter
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.Lc_eighth:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
