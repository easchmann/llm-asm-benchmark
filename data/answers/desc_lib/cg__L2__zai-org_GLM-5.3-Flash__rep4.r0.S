/* cg(long nx, long ny, long nz, long iters,
      const double *b, double *x, double *work)
   AVX (SSE2-compatible scalar parts), no calls, no AVX-512. */

    .text
    .globl cg
    .type  cg, @function
    .align 16

/* ------------------------------------------------------------------
   SCALAR_POINT pp : (*out_s) = 6*p_s - in-grid neighbours of p_s
   Inputs: pp = ptr to src elem s (may be %rsi or %r11),
           %rdi = ptr to out elem s, %rcx = k, %r8 = i, %r9 = j,
           %rax = 8*nz, %rdx = 8*(ny*nz),
           %r12 = nz, %r13 = ny, %r15 = nx.
   Clobbers: %rbp, %xmm1.                                           */
.macro SCALAR_POINT pp
    vmovsd (\pp), %xmm1
    vmulsd SIX(%rip), %xmm1, %xmm1
    test %rcx, %rcx            # k > 0
    jz .LS1\@
    vsubsd -8(\pp), %xmm1, %xmm1
.LS1\@:
    lea 1(%rcx), %rbp          # k < nz-1
    cmp %r12, %rbp
    jae .LS2\@
    vsubsd 8(\pp), %xmm1, %xmm1
.LS2\@:
    test %r9, %r9              # j > 0
    jz .LS3\@
    mov \pp, %rbp
    sub %rax, %rbp
    vsubsd (%rbp), %xmm1, %xmm1
.LS3\@:
    lea 1(%r9), %rbp           # j < ny-1
    cmp %r13, %rbp
    jae .LS4\@
    lea (\pp,%rax,1), %rbp
    vsubsd (%rbp), %xmm1, %xmm1
.LS4\@:
    test %r8, %r8              # i > 0
    jz .LS5\@
    mov \pp, %rbp
    sub %rdx, %rbp
    vsubsd (%rbp), %xmm1, %xmm1
.LS5\@:
    lea 1(%r8), %rbp           # i < nx-1
    cmp %r15, %rbp
    jae .LS6\@
    lea (\pp,%rdx,1), %rbp
    vsubsd (%rbp), %xmm1, %xmm1
.LS6\@:
    vmovsd %xmm1, (%rdi)
.endm

/* ------------------------------------------------------------------
   MATVEC : *(work+2n + s) = A * (src)_s   for all s.
   Input : %r10 = src base. Output array base read from 40(%rsp).
   Uses : %rbx=n, %r12=nz, %r13=ny, %r14=ny*nz, %r15=nx,
          %rax=8*nz, %rdx=8*(ny*nz) strides, %r8=i, %r9=j,
          %rcx=k, %rsi/%rdi running src/out elem pointers,
          %r11, %rbp temps.
   Clobbers: rax rcx rdx rsi rdi r8 r9 r11 rbp, xmm0-8.              */
.macro MATVEC
    vbroadcastsd SIX(%rip), %ymm8
    mov %r12, %rax
    shl $3, %rax               # rax = 8*nz
    mov %r14, %rdx
    shl $3, %rdx               # rdx = 8*(ny*nz)
    xor %r8, %r8               # i = 0
.LMVI\@:
    cmp %r15, %r8
    jae .LMVD\@
    xor %r9, %r9               # j = 0
.LMVJ\@:
    cmp %r13, %r9
    jae .LMVJD\@
    /* row start index s_ij0 = i*(ny*nz) + j*nz ; set src/out pointers */
    mov %r8, %r11
    imul %r14, %r11
    mov %r9, %rcx
    imul %r12, %rcx
    add %rcx, %r11
    lea (%r10,%r11,8), %rsi
    mov 40(%rsp), %rdi
    lea (%rdi,%r11,8), %rdi
    /* ---- point k = 0 ---- */
    xor %rcx, %rcx
    SCALAR_POINT %rsi
    cmp $1, %r12
    je .LMVN\@
    /* ---- point k = nz-1 ---- */
    lea -8(%rsi,%rax,1), %r11
    lea -8(%rdi,%rax,1), %rdi
    mov %r12, %rcx
    dec %rcx
    SCALAR_POINT %r11
    /* ---- interior k = 1 .. nz-2 ---- */
    add $8, %rsi               # src ptr -> k = 1
    add $8, %rdi               # out ptr -> k = 1 (from out(nz-1))
    sub %rax, %rdi
    add $8, %rdi
    mov $1, %rcx               # k = 1
    test %r8, %r8              # row interior?  (i != 0, i != nx-1,
    jz .LMVSI\@                #                 j != 0, j != ny-1)
    lea -1(%r15), %rbp
    cmp %r8, %rbp
    jle .LMVSI\@
    test %r9, %r9
    jz .LMVSI\@
    lea -1(%r13), %rbp
    cmp %r9, %rbp
    jle .LMVSI\@
    /* vectorized interior: full 4-lane blocks */
.LMVVB\@:
    lea -4(%r12), %rbp         # need k <= nz-5 for block k..k+3
    cmp %rcx, %rbp
    jle .LMVVS\@
    vmovupd (%rsi), %ymm0
    vmovupd -8(%rsi), %ymm1    # k-1
    vmovupd 8(%rsi), %ymm2     # k+1
    vmovupd (%rsi,%rax,1), %ymm3   # j+1
    mov %rsi, %r11
    sub %rax, %r11
    vmovupd (%r11), %ymm4      # j-1
    vmovupd (%rsi,%rdx,1), %ymm5   # i+1
    mov %rsi, %r11
    sub %rdx, %r11
    vmovupd (%r11), %ymm6      # i-1
    vmulpd %ymm8, %ymm0, %ymm0     # 6*p
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vsubpd %ymm7, %ymm0, %ymm0     # 6*p - sum(neighbours)
    vmovupd %ymm0, (%rdi)
    add $32, %rsi
    add $32, %rdi
    add $4, %rcx
    jmp .LMVVB\@
.LMVVS\@:
    lea -2(%r12), %rbp         # while k <= nz-2
    cmp %rcx, %rbp
    jl .LMVN\@
    SCALAR_POINT %rsi
    add $8, %rsi
    add $8, %rdi
    inc %rcx
    jmp .LMVVS\@
.LMVSI\@:
    lea -2(%r12), %rbp
    cmp %rcx, %rbp
    jl .LMVN\@
    SCALAR_POINT %rsi
    add $8, %rsi
    add $8, %rdi
    inc %rcx
    jmp .LMVSI\@
.LMVN\@:
    inc %r9
    jmp .LMVJ\@
.LMVJD\@:
    inc %r8
    jmp .LMVI\@
.LMVD\@:
.endm

/* ------------------------------------------------------------------
   DOT aa, bb : %xmm0 = sum_i aa[i]*bb[i], i=0..n-1  (%rbx = n).
   Clobbers: %rcx, %rsi, %rdi (advanced), xmm0,2,3,4,5,6.            */
.macro DOT aa, bb
    vxorpd %xmm4, %xmm4, %xmm4
    vxorpd %xmm5, %xmm5, %xmm5
    vxorpd %xmm0, %xmm0, %xmm0
    mov %rbx, %rcx
.LDT8\@:
    cmp $8, %rcx
    jb .LDTR\@
    vmovupd (\aa), %ymm2
    vmulpd (\bb), %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    vmovupd 32(\aa), %ymm3
    vmulpd 32(\bb), %ymm3, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5
    add $64, \aa
    add $64, \bb
    sub $8, %rcx
    jmp .LDT8\@
.LDTR\@:
    test %rcx, %rcx
    jz .LDTH\@
    vmovsd (\aa), %xmm2
    vmulsd (\bb), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, \aa
    add $8, \bb
    dec %rcx
    jmp .LDTR\@
.LDTH\@:
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vaddpd %xmm5, %xmm4, %xmm4
    vaddpd %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm0
.endm

/* ------------------------------------------------------------------
   AXPY dd, ss, vcc, scc, vop, sop :
   dd[i] = dd[i] \sop \vcc * ss[i]   for i=0..n-1  (%rbx = n).
   vop in {vaddpd, vsubpd}, sop in {vaddsd, vsubsd}.
   Clobbers: %rcx, %rsi, %rdi (advanced), xmm0, ymm0, ymm1.          */
.macro AXPY dd, ss, vcc, scc, vop, sop
    mov %rbx, %rcx
.LAX8\@:
    cmp $4, %rcx
    jb .LAXR\@
    vmovupd (\dd), %ymm0
    vmulpd (\ss), \vcc, %ymm1
    \vop %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (\dd)
    add $32, \dd
    add $32, \ss
    sub $4, %rcx
    jmp .LAX8\@
.LAXR\@:
    test %rcx, %rcx
    jz .LAXD\@
    vmovsd (\ss), %xmm1
    vmulsd \scc, %xmm1, %xmm1
    vmovsd (\dd), %xmm0
    \sop %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (\dd)
    add $8, \dd
    add $8, \ss
    dec %rcx
    jmp .LAXR\@
.LAXD\@:
.endm

cg:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $88, %rsp

    /* frame: 0:iters 8:b 16:x 24:r(=work) 32:n 40:ap(work+2n)
              48:p(work+n) 72:rr 80:s α/β scratch                    */
    mov %rdi, %r15              # nx
    mov %rsi, %r13              # ny
    mov %rdx, %r12              # nz
    mov %rsi, %r14
    imul %rdx, %r14             # sy = ny*nz
    mov %r14, %rbx
    imul %r15, %rbx             # n = nx*ny*nz
    mov %rcx, 0(%rsp)           # iters
    mov %r8, 8(%rsp)            # b
    mov %r9, 16(%rsp)           # x
    mov 144(%rsp), %rax         # work (1st stack arg)
    mov %rax, 24(%rsp)          # r base
    mov %rbx, 32(%rsp)          # n
    lea (%rax,%rbx,8), %rax
    lea (%rax,%rbx,8), %rax
    mov %rax, 40(%rsp)          # ap base = work + 2n
    mov 24(%rsp), %rax
    lea (%rax,%rbx,8), %rax
    mov %rax, 48(%rsp)          # p base = work + n

    /* ap = A x */
    mov 16(%rsp), %r10
    MATVEC

    /* r = b - ap ; p = r ; rr = r.r */
    mov 8(%rsp), %rsi           # b
    mov 40(%rsp), %rdi          # ap
    mov 24(%rsp), %r8           # r
    mov 48(%rsp), %r9           # p
    vxorpd %xmm4, %xmm4, %xmm4
    vxorpd %xmm0, %xmm0, %xmm0
    mov %rbx, %rcx
.LIN8:
    cmp $8, %rcx
    jb .LINR
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vsubpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    vmovupd %ymm1, (%r9)
    vmulpd %ymm1, %ymm1, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    vmovupd 32(%rsi), %ymm1
    vmovupd 32(%rdi), %ymm2
    vsubpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, 32(%r8)
    vmovupd %ymm1, 32(%r9)
    vmulpd %ymm1, %ymm1, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    add $64, %rsi
    add $64, %rdi
    add $64, %r8
    add $64, %r9
    sub $8, %rcx
    jmp .LIN8
.LINR:
    test %rcx, %rcx
    jz .LINH
    vmovsd (%rsi), %xmm1
    vsubsd (%rdi), %xmm1, %xmm1
    vmovsd %xmm1, (%r8)
    vmovsd %xmm1, (%r9)
    vmulsd %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdi
    add $8, %r8
    add $8, %r9
    dec %rcx
    jmp .LINR
.LINH:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd %xmm1, %xmm4, %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)       # rr = r0.r0

.LITER:
    mov 0(%rsp), %rcx
    test %rcx, %rcx
    jz .LRET
    dec %rcx
    mov %rcx, 0(%rsp)
    movsd 72(%rsp), %xmm0
    comisd ZERO(%rip), %xmm0
    je .LRET                    # rr == 0: already converged

    /* ap = A p */
    mov 48(%rsp), %r10
    MATVEC

    /* pAp = p.ap */
    mov 48(%rsp), %rsi
    mov 40(%rsp), %rdi
    DOT %rsi, %rdi

    /* alpha = rr / pAp */
    movsd 72(%rsp), %xmm3
    vdivsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, 80(%rsp)
    vbroadcastsd 80(%rsp), %ymm3

    /* x += alpha * p */
    mov 16(%rsp), %rsi
    mov 48(%rsp), %rdi
    AXPY %rsi, %rdi, %ymm3, %xmm3, vaddpd, vaddsd

    /* r -= alpha * ap */
    mov 24(%rsp), %rsi
    mov 40(%rsp), %rdi
    AXPY %rsi, %rdi, %ymm3, %xmm3, vsubpd, vsubsd

    /* rr_new = r.r */
    mov 24(%rsp), %rsi
    mov 24(%rsp), %rdi
    DOT %rsi, %rdi

    /* beta = rr_new / rr ; save rr_new */
    movsd 72(%rsp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm4
    movsd %xmm0, 72(%rsp)
    vmovsd %xmm4, 80(%rsp)
    vbroadcastsd 80(%rsp), %ymm4

    /* p += beta * r    (= r + beta*p) */
    mov 48(%rsp), %rsi
    mov 24(%rsp), %rdi
    AXPY %rsi, %rdi, %ymm4, %xmm4, vaddpd, vaddsd

    jmp .LITER

.LRET:
    movsd 72(%rsp), %xmm0
    add $88, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size cg, .-cg

    .section .rodata
    .align 32
SIXV:
    .double 6.0, 6.0, 6.0, 6.0
SIX:
    .double 6.0
ZERO:
    .double 0.0

    .section .note.GNU-stack,"",@progbits
