        .text
        .globl  fft
        .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
fft:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r10
        shl     $4, %r10                # r10 = nb = n*16 (total bytes per array)

# ---------------------------------------------------------------
# bit-reversed copy:  y[rev(i)] = x[i]
# r8 = i*16, r9 = rev(i)*16
# ---------------------------------------------------------------
        xor     %r8, %r8
        xor     %r9, %r9
.Lbr:
        movupd  (%rdx,%r8), %xmm0
        movupd  %xmm0, (%rcx,%r9)
        add     $16, %r8
        cmp     %r10, %r8
        jae     .Lbrdone
        mov     %r10, %r11
        shr     $1, %r11                # bit = (n/2)*16
.Lbrinc:
        test    %r11, %r9
        jz      .Lbrset
        xor     %r11, %r9
        shr     $1, %r11
        jmp     .Lbrinc
.Lbrset:
        xor     %r11, %r9
        jmp     .Lbr
.Lbrdone:

# ---------------------------------------------------------------
# stage loop
# r12 = lenb = len*16 , r13 = hb = (len/2)*16 , r14 = stepb = (n/len)*16
# ---------------------------------------------------------------
        mov     $32, %r12
        mov     $16, %r13
        mov     %rdi, %r14
        shl     $3, %r14                # (n/2)*16 = n*8

.Lstage:
        cmp     %r10, %r12
        ja      .Ldone                  # len > n  ->  finished
        lea     (%rcx,%r10), %r15       # yend = y + nb
        mov     %rcx, %rax              # block base pointer
        cmp     $32, %r12
        jne     .Lgen

# ---- stage len == 2 : twiddle is 1 ----
.Ll2:
        vmovupd (%rax), %ymm0           # [ar,ai,br,bi]
        vextractf128 $1, %ymm0, %xmm1   # [br,bi]
        vaddpd  %xmm1, %xmm0, %xmm2     # a+b
        vsubpd  %xmm1, %xmm0, %xmm3     # a-b
        vmovupd %xmm2, (%rax)
        vmovupd %xmm3, 16(%rax)
        add     $32, %rax
        cmp     %r15, %rax
        jb      .Ll2
        jmp     .Lnext

# ---- general stage : h >= 2, two butterflies per iteration ----
.Lgen:
.Lblk:
        mov     %rsi, %r8               # tp = tw
        mov     %rax, %rbx              # p = block base
        lea     (%rax,%r13), %rbp       # q = p + hb
        lea     (%rax,%r13), %r9        # p end
.Lj:
        vmovupd (%r8), %xmm2                    # w0
        vinsertf128 $1, (%r8,%r14), %ymm2, %ymm2 # w = [wr0,wi0,wr1,wi1]
        vmovupd (%rbp), %ymm1                   # b = [br0,bi0,br1,bi1]
        vmovddup %ymm2, %ymm3                   # [wr0,wr0,wr1,wr1]
        vshufpd $0xF, %ymm2, %ymm2, %ymm4       # [wi0,wi0,wi1,wi1]
        vshufpd $0x5, %ymm1, %ymm1, %ymm5       # [bi0,br0,bi1,br1]
        vmulpd  %ymm1, %ymm3, %ymm3             # wr*br , wr*bi
        vmulpd  %ymm5, %ymm4, %ymm4             # wi*bi , wi*br
        vaddsubpd %ymm4, %ymm3, %ymm6           # t = w*b
        vmovupd (%rbx), %ymm0                   # a
        vaddpd  %ymm6, %ymm0, %ymm7             # a+t
        vsubpd  %ymm6, %ymm0, %ymm1             # a-t
        vmovupd %ymm7, (%rbx)
        vmovupd %ymm1, (%rbp)
        add     $32, %rbx
        add     $32, %rbp
        lea     (%r8,%r14,2), %r8               # tp += 2*stepb
        cmp     %r9, %rbx
        jb      .Lj
        add     %r12, %rax
        cmp     %r15, %rax
        jb      .Lblk

.Lnext:
        shl     $1, %r12
        shl     $1, %r13
        shr     $1, %r14
        jmp     .Lstage

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
