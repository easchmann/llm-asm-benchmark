# mm2.S — GNU as, AT&T syntax, x86-64 System V
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D);
#
#  tmp = alpha * (A * B)          (ni x nk) * (nk x nj) -> (ni x nj)
#  D   = beta  * D + tmp * C      (ni x nj) * (nj x nl) -> (ni x nl)
#
# Register saves: rbx, rbp, r12, r15. Only AVX (no AVX-512, no FMA required).

    .text
    .p2align 4
    .globl mm2
    .type mm2, @function
mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r15
    sub     $56, %rsp                     # keeps %rsp 16-byte aligned

    # Stack layout (offsets from %rsp):
    #   0: alpha   8: beta   16: ni   24: nl   32: tmp
    # Stack arguments (caller's frame): 96: B   104: C   112: D
    movsd   %xmm0, (%rsp)                 # save alpha
    movsd   %xmm1, 8(%rsp)                # save beta
    mov     %rdi, 16(%rsp)                # save ni
    mov     %rcx, 24(%rsp)                # save nl
    mov     %r8, 32(%rsp)                 # save tmp base

    # ---------------- Phase 1: tmp = alpha * (A * B) ----------------
    mov     %rsi, %rbx
    shl     $3, %rbx                      # rbx = 8*nj (row byte stride)
    mov     %r8, %rsi                     # rsi = current tmp row pointer
    mov     %rdx, %r12
    shl     $3, %r12                      # r12 = 8*nk (A row byte stride)
    vbroadcastsd (%rsp), %ymm5            # ymm5 = alpha (all lanes)
    # r9 walks A element-by-element ( αυτο advance = next row start)
    # rdi = ni countdown, rdx = nk (kept for k-loop reload)

.Lrow:
    # zero tmp row [rsi .. rsi+rbx)
    xor     %eax, %eax
    vxorpd  %ymm3, %ymm3, %ymm3
.Lzv:
    lea     32(%rax), %r8
    cmp     %rbx, %r8
    ja      .Lzt
    vmovupd %ymm3, (%rsi,%rax)
    add     $32, %rax
    jmp     .Lzv
.Lzt:
    cmp     %rbx, %rax
    jae     .Lzd
    vmovsd  %xmm3, (%rsi,%rax)
    add     $8, %rax
    jmp     .Lzt
.Lzd:
    mov     %rdx, %rcx                    # k countdown = nk
    mov     96(%rsp), %r11                # r11 = B base
.Lk:
    vbroadcastsd (%r9), %ymm0             # ymm0 = A[i,k]
    xor     %eax, %eax
.Ljv:
    lea     32(%rax), %r8
    cmp     %rbx, %r8
    ja      .Ljt
    vmovupd (%rsi,%rax), %ymm1            # tmp[i, j..j+3]
    vmovupd (%r11,%rax), %ymm2            # B[k, j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2           # a * B
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax)
    add     $32, %rax
    jmp     .Ljv
.Ljt:
    cmp     %rbx, %rax
    jae     .Lkd
    vmovsd  (%r11,%rax), %xmm1            # B[k,j]
    vmulsd  %xmm0, %xmm1, %xmm1           # * a
    vaddsd  (%rsi,%rax), %xmm1, %xmm1     # += tmp[i,j]
    vmovsd  %xmm1, (%rsi,%rax)
    add     $8, %rax
    jmp     .Ljt
.Lkd:
    add     $8, %r9                       # next A element (= next row when row done)
    add     %rbx, %r11                    # next B row
    dec     %rcx
    jnz     .Lk
    # scale row by alpha
    xor     %eax, %eax
.Lsc:
    lea     32(%rax), %r8
    cmp     %rbx, %r8
    ja      .Lst
    vmovupd (%rsi,%rax), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax)
    add     $32, %rax
    jmp     .Lsc
.Lst:
    cmp     %rbx, %rax
    jae     .Lscd
    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  (%rsp), %xmm1, %xmm1          # *= alpha
    vmovsd  %xmm1, (%rsi,%rax)
    add     $8, %rax
    jmp     .Lst
.Lscd:
    add     %rbx, %rsi                    # next tmp row
    dec     %rdi
    jnz     .Lrow

    # ---------------- Phase 2: D = beta*D + tmp*C ----------------
    mov     %rbx, %r12                    # r12 = 8*nj (tmp row stride)
    mov     %rbx, %rdx
    shr     $3, %rdx                      # rdx = nj (reduction count)
    mov     32(%rsp), %rbx                # rbx = tmp base (current row ptr)
    mov     104(%rsp), %r15               # r15 = C base
    mov     112(%rsp), %r10               # r10 = D base (current row ptr)
    mov     24(%rsp), %rbp
    shl     $3, %rbp                      # rbp = 8*nl (D row stride / j limit)
    mov     16(%rsp), %rdi                # rdi = ni countdown
    vbroadcastsd 8(%rsp), %ymm4           # ymm4 = beta (all lanes)

.Lp2row:
    xor     %eax, %eax                    # rax = byte offset within D row
.Lp2j:
    lea     32(%rax), %r9
    cmp     %rbp, %r9
    ja      .Lp2t
    vmovupd (%r10,%rax), %ymm1            # D[i, j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm1           # * beta
    mov     %rbx, %r8                     # walks tmp[i, 0..nj-1]
    mov     %r15, %r11
    add     %rax, %r11                    # C[k, j]
    mov     %rdx, %rsi                    # k countdown = nj
.Lp2k:
    vbroadcastsd (%r8), %ymm0             # tmp[i,k]
    vmovupd (%r11), %ymm2                 # C[k, j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $8, %r8
    add     %rbp, %r11                    # next C row
    dec     %rsi
    jnz     .Lp2k
    vmovupd %ymm1, (%r10,%rax)
    add     $32, %rax
    jmp     .Lp2j
.Lp2t:
    cmp     %rbp, %rax
    jae     .Lp2n
    # scalar tail (fewer than 4 columns left)
    vmovsd  (%r10,%rax), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1           # * beta
    mov     %rbx, %r8
    mov     %r15, %r11
    add     %rax, %r11
    mov     %rdx, %rsi
.Lp2ks:
    vmovsd  (%r8), %xmm0                  # tmp[i,k]
    vmovsd  (%r11), %xmm2                 # C[k,j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $8, %r8
    add     %rbp, %r11
    dec     %rsi
    jnz     .Lp2ks
    vmovsd  %xmm1, (%r10,%rax)
    add     $8, %rax
    jmp     .Lp2t
.Lp2n:
    add     %r12, %rbx                    # next tmp row
    add     %rbp, %r10                    # next D row
    dec     %rdi
    jnz     .Lp2row

    add     $56, %rsp
    pop     %r15
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size mm2, .-mm2
