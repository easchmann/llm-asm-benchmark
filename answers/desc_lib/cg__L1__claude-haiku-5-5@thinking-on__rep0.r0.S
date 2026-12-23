# cg: conjugate gradient for the 3D grid operator A(u) = 6u - (in-grid neighbours)
# GNU as, AT&T syntax, x86-64 SysV.
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# work layout: r = work[0..N), p = work[N..2N), q = work[2N..3N)

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .text
    .globl cg
    .type  cg, @function
cg:
    push %rbp
    mov  %rsp, %rbp
    sub  $160, %rsp

    # ---- frame slots (rbp-relative) ----
    # -8 nx  -16 ny  -24 nz  -32 N  -40 iters  -48 b  -56 x
    # -64 r  -72 p  -80 q  -88 rr  -96 alpha  -104 pq/beta
    # -112 rr_new  -120 A_src  -128 A_dst  -136 A_return_address
    # -144 S = ny*nz

    mov  %rdi, -8(%rbp)
    mov  %rsi, -16(%rbp)
    mov  %rdx, -24(%rbp)
    mov  %rcx, -40(%rbp)
    mov  %r8,  -48(%rbp)
    mov  %r9,  -56(%rbp)
    mov  16(%rbp), %rax          # 7th argument: work
    mov  %rax, -64(%rbp)         # r = work

    mov  -16(%rbp), %rax
    imulq -24(%rbp), %rax        # ny*nz
    mov  %rax, -144(%rbp)        # S
    imulq -8(%rbp), %rax         # nx*ny*nz
    mov  %rax, -32(%rbp)         # N

    mov  -32(%rbp), %rdx
    shl  $3, %rdx                # 8N bytes
    mov  -64(%rbp), %rax
    lea  (%rax,%rdx), %r10
    mov  %r10, -72(%rbp)         # p = work + N
    lea  (%r10,%rdx), %r11
    mov  %r11, -80(%rbp)         # q = work + 2N

    # ---- r = b - A(x) ----
    mov  -56(%rbp), %rax
    mov  %rax, -120(%rbp)        # src = x
    mov  -64(%rbp), %rax
    mov  %rax, -128(%rbp)        # dst = r
    lea  .Lpre_ret(%rip), %rax
    mov  %rax, -136(%rbp)
    jmp  apply_A
.Lpre_ret:
    xor  %rax, %rax
.Lpre_b:
    cmp  -32(%rbp), %rax
    jge  .Lpre_bd
    mov  -48(%rbp), %rcx
    movsd (%rcx,%rax,8), %xmm0   # b[n]
    mov  -64(%rbp), %rdx
    movsd (%rdx,%rax,8), %xmm1   # A(x)[n]
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    inc  %rax
    jmp  .Lpre_b
.Lpre_bd:

    # ---- p = r ; rr = r.r ----
    xor  %rax, %rax
    xorpd %xmm3, %xmm3
    mov  -64(%rbp), %rdx         # r
    mov  -72(%rbp), %rcx         # p
.Lpre_c:
    cmp  -32(%rbp), %rax
    jge  .Lpre_cd
    movsd (%rdx,%rax,8), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm3
    inc  %rax
    jmp  .Lpre_c
.Lpre_cd:
    movsd %xmm3, -88(%rbp)       # rr

    # ---- main iteration loop ----
.Ltop:
    cmpq $0, -40(%rbp)
    jle  .Lexit

    # q = A(p)
    mov  -72(%rbp), %rax
    mov  %rax, -120(%rbp)
    mov  -80(%rbp), %rax
    mov  %rax, -128(%rbp)
    lea  .Lafter_A(%rip), %rax
    mov  %rax, -136(%rbp)
    jmp  apply_A
.Lafter_A:

    # pq = p.q
    xor  %rax, %rax
    xorpd %xmm0, %xmm0
    mov  -72(%rbp), %rdx
    mov  -80(%rbp), %rcx
.Lpq:
    cmp  -32(%rbp), %rax
    jge  .Lpqd
    movsd (%rdx,%rax,8), %xmm1
    mulsd (%rcx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc  %rax
    jmp  .Lpq
.Lpqd:
    movsd %xmm0, -104(%rbp)

    # alpha = rr / pq
    movsd -88(%rbp), %xmm0
    divsd -104(%rbp), %xmm0
    movsd %xmm0, -96(%rbp)

    # x += alpha*p ; r -= alpha*q ; rr_new = r.r
    xor  %rax, %rax
    xorpd %xmm3, %xmm3
    movsd -96(%rbp), %xmm4
    mov  -56(%rbp), %rdx         # x
    mov  -72(%rbp), %rcx         # p
    mov  -80(%rbp), %r8          # q
    mov  -64(%rbp), %r9          # r
.Lupd:
    cmp  -32(%rbp), %rax
    jge  .Lupdd
    movsd (%rcx,%rax,8), %xmm0
    mulsd %xmm4, %xmm0
    addsd (%rdx,%rax,8), %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm4, %xmm1
    movsd (%r9,%rax,8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r9,%rax,8)
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm3
    inc  %rax
    jmp  .Lupd
.Lupdd:
    movsd %xmm3, -112(%rbp)      # rr_new

    # beta = rr_new / rr
    movsd -112(%rbp), %xmm4
    divsd -88(%rbp), %xmm4

    # p = r + beta*p
    xor  %rax, %rax
    mov  -72(%rbp), %rcx         # p
    mov  -64(%rbp), %r9          # r
.Lpupd:
    cmp  -32(%rbp), %rax
    jge  .Lpupdd
    movsd (%rcx,%rax,8), %xmm0
    mulsd %xmm4, %xmm0
    addsd (%r9,%rax,8), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    inc  %rax
    jmp  .Lpupd
.Lpupdd:

    # rr = rr_new
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -88(%rbp)

    decq -40(%rbp)
    jmp  .Ltop

.Lexit:
    movsd -88(%rbp), %xmm0
    leave
    ret
.size cg, .-cg

# ------------------------------------------------------------------
# apply_A: dst = A(src), where src = -120(%rbp), dst = -128(%rbp).
# Returns by "jmp *-136(%rbp)" (no call instruction is used).
# Clobbers rax, rdi, rsi, r8-r11, xmm0-xmm2.
# ------------------------------------------------------------------
apply_A:
    mov  -120(%rbp), %rdi        # src
    mov  -128(%rbp), %rsi        # dst
    xor  %r8, %r8                # i
.Lai:
    cmp  -8(%rbp), %r8
    jge  .Laidone
    xor  %r9, %r9                # j
.Laj:
    cmp  -16(%rbp), %r9
    jge  .Laj_end
    xor  %r10, %r10              # k
.Lak:
    cmp  -24(%rbp), %r10
    jge  .Lak_end

    # rax = idx = (i*ny + j)*nz + k
    mov  %r8, %rax
    imulq -16(%rbp), %rax
    add  %r9, %rax
    imulq -24(%rbp), %rax
    add  %r10, %rax

    xorpd %xmm1, %xmm1           # neighbour sum

    # k-1
    test %r10, %r10
    jz   .Lnk1
    movsd -8(%rdi,%rax,8), %xmm2
    addsd %xmm2, %xmm1
.Lnk1:
    # k+1
    mov  -24(%rbp), %r11
    dec  %r11
    cmp  %r11, %r10
    jge  .Lnk2
    movsd 8(%rdi,%rax,8), %xmm2
    addsd %xmm2, %xmm1
.Lnk2:
    # j-1  (stride nz)
    test %r9, %r9
    jz   .Lnj1
    mov  %rax, %r11
    sub  -24(%rbp), %r11
    movsd (%rdi,%r11,8), %xmm2
    addsd %xmm2, %xmm1
.Lnj1:
    # j+1
    mov  -16(%rbp), %r11
    dec  %r11
    cmp  %r11, %r9
    jge  .Lnj2
    mov  %rax, %r11
    add  -24(%rbp), %r11
    movsd (%rdi,%r11,8), %xmm2
    addsd %xmm2, %xmm1
.Lnj2:
    # i-1  (stride ny*nz)
    test %r8, %r8
    jz   .Lni1
    mov  %rax, %r11
    sub  -144(%rbp), %r11
    movsd (%rdi,%r11,8), %xmm2
    addsd %xmm2, %xmm1
.Lni1:
    # i+1
    mov  -8(%rbp), %r11
    dec  %r11
    cmp  %r11, %r8
    jge  .Lni2
    mov  %rax, %r11
    add  -144(%rbp), %r11
    movsd (%rdi,%r11,8), %xmm2
    addsd %xmm2, %xmm1
.Lni2:
    # dst = 6*u - sum
    movsd (%rdi,%rax,8), %xmm0
    mulsd .Lsix(%rip), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)

    inc  %r10
    jmp  .Lak
.Lak_end:
    inc  %r9
    jmp  .Laj
.Laj_end:
    inc  %r8
    jmp  .Lai
.Laidone:
    jmp  *-136(%rbp)

    .section .note.GNU-stack,"",@progbits
