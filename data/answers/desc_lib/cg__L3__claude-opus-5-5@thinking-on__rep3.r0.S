    .text

# SUBV: for a in [0, rdx): rdi[a] -= rsi[a]   (clobbers rax, rcx, ymm0)
.macro SUBV
    xor     %eax, %eax
.Lsv\@:
    lea     4(%rax), %rcx
    cmp     %rdx, %rcx
    ja      .Lsvt\@
    vmovupd (%rdi,%rax,8), %ymm0
    vsubpd  (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    mov     %rcx, %rax
    jmp     .Lsv\@
.Lsvt\@:
    cmp     %rdx, %rax
    jae     .Lsvd\@
    vmovsd  (%rdi,%rax,8), %xmm0
    vsubsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    inc     %rax
    jmp     .Lsvt\@
.Lsvd\@:
.endm

# MATVEC: r11 = A * r10. Uses r12=N, r13=P, r14=nz, 0(rsp)=nx, 8(rsp)=ny, 24(rsp)=rows
.macro MATVEC
    vbroadcastsd .Lsix(%rip), %ymm7
    xor     %eax, %eax
.Lms\@:
    lea     4(%rax), %rcx
    cmp     %r12, %rcx
    ja      .Lmst\@
    vmulpd  (%r10,%rax,8), %ymm7, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    mov     %rcx, %rax
    jmp     .Lms\@
.Lmst\@:
    cmp     %r12, %rax
    jae     .Lmsd\@
    vmulsd  (%r10,%rax,8), %xmm7, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     .Lmst\@
.Lmsd\@:
    # i-direction
    cmpq    $1, 0(%rsp)
    jbe     .Lnoi\@
    mov     %r12, %rdx
    sub     %r13, %rdx
    lea     (%r11,%r13,8), %rdi
    mov     %r10, %rsi
    SUBV
    mov     %r11, %rdi
    lea     (%r10,%r13,8), %rsi
    SUBV
.Lnoi\@:
    # j-direction
    cmpq    $1, 8(%rsp)
    jbe     .Lnoj\@
    mov     %r13, %rdx
    sub     %r14, %rdx
    xor     %r8d, %r8d
    xor     %r9d, %r9d
.Lj\@:
    lea     (%r11,%r9), %rdi
    lea     (%rdi,%r14,8), %rdi
    lea     (%r10,%r9), %rsi
    SUBV
    lea     (%r11,%r9), %rdi
    lea     (%r10,%r9), %rsi
    lea     (%rsi,%r14,8), %rsi
    SUBV
    lea     (%r9,%r13,8), %r9
    inc     %r8
    cmp     0(%rsp), %r8
    jb      .Lj\@
.Lnoj\@:
    # k-direction
    cmp     $1, %r14
    jbe     .Lnok\@
    lea     -1(%r14), %rdx
    xor     %r8d, %r8d
    xor     %r9d, %r9d
.Lk\@:
    lea     8(%r11,%r9), %rdi
    lea     (%r10,%r9), %rsi
    SUBV
    lea     (%r11,%r9), %rdi
    lea     8(%r10,%r9), %rsi
    SUBV
    lea     (%r9,%r14,8), %r9
    inc     %r8
    cmp     24(%rsp), %r8
    jb      .Lk\@
.Lnok\@:
.endm

# DOT a, b -> xmm0 (length r12). Clobbers rax, rcx, ymm0, ymm1
.macro DOT a, b
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
.Ld\@:
    lea     4(%rax), %rcx
    cmp     %r12, %rcx
    ja      .Ldt\@
    vmovupd (\a,%rax,8), %ymm1
    vmulpd  (\b,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    mov     %rcx, %rax
    jmp     .Ld\@
.Ldt\@:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldt2\@:
    cmp     %r12, %rax
    jae     .Ldd\@
    vmovsd  (\a,%rax,8), %xmm1
    vmulsd  (\b,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Ldt2\@
.Ldd\@:
.endm

    .globl  cg
    .type   cg, @function
cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     56(%rsp), %rax          # work
    sub     $64, %rsp
    mov     %rdi, 0(%rsp)           # nx
    mov     %rsi, 8(%rsp)           # ny
    mov     %rsi, %r13
    imul    %rdx, %r13              # P = ny*nz
    mov     %rdi, %r12
    imul    %r13, %r12              # N
    mov     %rdi, %r10
    imul    %rsi, %r10
    mov     %r10, 24(%rsp)          # rows = nx*ny
    mov     %rax, 16(%rsp)          # r
    lea     (%rax,%r12,8), %r10
    mov     %r10, 32(%rsp)          # p
    lea     (%r10,%r12,8), %r10
    mov     %r10, 40(%rsp)          # q
    mov     %rdx, %r14
    mov     %rcx, %r15
    mov     %r8, %rbx
    mov     %r9, %rbp

    # q = A x
    mov     %rbp, %r10
    mov     40(%rsp), %r11
    MATVEC

    # r = b - q ; p = r
    mov     16(%rsp), %rdi
    mov     32(%rsp), %rsi
    mov     40(%rsp), %rdx
    xor     %eax, %eax
.Linit:
    lea     4(%rax), %rcx
    cmp     %r12, %rcx
    ja      .Linitt
    vmovupd (%rbx,%rax,8), %ymm0
    vsubpd  (%rdx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    vmovupd %ymm0, (%rsi,%rax,8)
    mov     %rcx, %rax
    jmp     .Linit
.Linitt:
    cmp     %r12, %rax
    jae     .Linitd
    vmovsd  (%rbx,%rax,8), %xmm0
    vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    vmovsd  %xmm0, (%rsi,%rax,8)
    inc     %rax
    jmp     .Linitt
.Linitd:
    DOT     %rdi, %rdi
    vmovsd  %xmm0, 48(%rsp)         # rr

    test    %r15, %r15
    jz      .Lend
.Liter:
    mov     32(%rsp), %r10
    mov     40(%rsp), %r11
    MATVEC
    mov     32(%rsp), %rsi
    mov     40(%rsp), %rdx
    DOT     %rsi, %rdx
    vmovsd  48(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1     # alpha = rr / pAp
    vmovsd  %xmm1, 56(%rsp)
    vbroadcastsd 56(%rsp), %ymm6

    mov     32(%rsp), %rsi          # p
    mov     16(%rsp), %rdi          # r
    mov     40(%rsp), %rdx          # q
    vxorpd  %ymm5, %ymm5, %ymm5
    xor     %eax, %eax
.Lupd:
    lea     4(%rax), %rcx
    cmp     %r12, %rcx
    ja      .Lupdt
    vmulpd  (%rsi,%rax,8), %ymm6, %ymm1
    vaddpd  (%rbp,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rbp,%rax,8)
    vmulpd  (%rdx,%rax,8), %ymm6, %ymm2
    vmovupd (%rdi,%rax,8), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi,%rax,8)
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    mov     %rcx, %rax
    jmp     .Lupd
.Lupdt:
    vextractf128 $1, %ymm5, %xmm1
    vaddpd  %xmm1, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
.Lupdt2:
    cmp     %r12, %rax
    jae     .Lupdd
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vaddsd  (%rbp,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp,%rax,8)
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm6, %xmm2, %xmm2
    vmovsd  (%rdi,%rax,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi,%rax,8)
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    inc     %rax
    jmp     .Lupdt2
.Lupdd:
    vdivsd  48(%rsp), %xmm5, %xmm4  # beta = rrnew / rr
    vmovsd  %xmm5, 48(%rsp)
    vmovsd  %xmm4, 56(%rsp)
    vbroadcastsd 56(%rsp), %ymm4

    # p = r + beta p
    xor     %eax, %eax
.Lpu:
    lea     4(%rax), %rcx
    cmp     %r12, %rcx
    ja      .Lput
    vmulpd  (%rsi,%rax,8), %ymm4, %ymm1
    vaddpd  (%rdi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    mov     %rcx, %rax
    jmp     .Lpu
.Lput:
    cmp     %r12, %rax
    jae     .Lpud
    vmulsd  (%rsi,%rax,8), %xmm4, %xmm1
    vaddsd  (%rdi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    inc     %rax
    jmp     .Lput
.Lpud:
    dec     %r15
    jnz     .Liter

.Lend:
    vmovsd  48(%rsp), %xmm0
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   cg, .-cg

    .section .rodata
    .align  8
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
