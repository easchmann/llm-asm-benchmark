# mm3: G = (A*B)(C*D)
#   ni,nj,nk,nl,nm : sizes (runtime, >= 1)
#   A : ni x nk    B : nk x nj    -> E : ni x nj
#   C : nj x nm    D : nm x nl    -> F : nj x nl
#   G = E * F : ni x nl
# All row-major, doubles.

    .text
    .globl  mm3
    .type   mm3, @function

# ------------------------------------------------------------------
# Generic kernel (used three times via a macro).
# Register inputs:
#   rdi = number of rows of dst
#   rsi = number of cols of dst (= column count of src2, src2 row stride)
#   rdx = inner dimension K (src1 row length; src1 rows are contiguous)
#   r9  = dst base      (dstR x dstC)
#   r10 = src1 base     (dstR x K, row-major)
#   r8  = src2 base     (K x dstC, row-major)
# dst is zeroed row by row, then accumulated: dst[i][*] += src1[i][k] * src2[k][*]
# Uses AVX (no AVX-512, no FMA3 needed).
# Clobbers rax,rcx,rdx,rsi,r9-r15; preserves r8, r10, rdi.
# ------------------------------------------------------------------
.macro MMKERNEL
    vxorps  ymm7, ymm7, ymm7          # zero constant
    mov     r15, r9                   # dst row pointer (walks by dst row stride)
    mov     rbx, rdi                  # row counter
    mov     r12, rsi
    shr     r12, 2                    # full 4-wide chunk count
    mov     r13, rsi
    and     r13, 3                    # scalar remainder count (0..3)
    mov     r11, rsi
    shl     r11, 3                    # dst/src2 row stride in bytes
    mov     r9, rdx                   # save K
0:                                            # ---- row loop ----
    # zero current dst row (r15) via rax
    mov     rax, r15
    mov     rcx, r12
    test    rcx, rcx
    jz      2f
1:  vmovupd [rax], ymm7
    add     rax, 32
    dec     rcx
    jnz     1b
2:  mov     rcx, r13
    test    rcx, rcx
    jz      4f
3:  vmovsd  [rax], xmm7
    add     rax, 8
    dec     rcx
    jnz     3b
4:  # ---- k accumulate loop over this row ----
    mov     r14, r10                  # src1 element pointer (contiguous over k)
    mov     rcx, r8                   # src2 row pointer (walks by src2 stride)
    mov     rdx, r9                   # k counter
5:  vbroadcastsd ymm0, [r14]          # ymm0 = src1[i][k] in all lanes
    add     r14, 8
    mov     rax, r15                  # dst column pointer
    mov     rsi, r12
    test    rsi, rsi
    jz      7f
6:  vmovupd ymm1, [rax]
    vmulpd  ymm2, ymm0, [rcx]
    vaddpd  ymm1, ymm1, ymm2
    vmovupd [rax], ymm1
    add     rax, 32
    add     rcx, 32
    dec     rsi
    jnz     6b
7:  mov     rsi, r13
    test    rsi, rsi
    jz      9f
8:  vmovsd  xmm1, [rcx]
    vmulsd  xmm1, xmm1, xmm0
    vaddsd  xmm1, xmm1, [rax]
    vmovsd  [rax], xmm1
    add     rax, 8
    add     rcx, 8
    dec     rsi
    jnz     8b
9:  dec     rdx                       # next k (rcx already advanced one src2 row)
    jnz     5b
    add     r15, r11                  # next dst row
    dec     rbx
    jnz     0b
.endm

# ------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
# Register args: ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9
# Stack args:    A=[rsp+8] B=[rsp+16] F=[rsp+24] C=[rsp+32] D=[rsp+40] G=[rsp+48]
# ------------------------------------------------------------------
mm3:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 96                   # local copies (5*8 + 96 = 136 below entry rsp)

    # save register arguments
    mov     [rsp+0],  rdi             # ni
    mov     [rsp+8],  rsi             # nj
    mov     [rsp+16], rdx             # nk
    mov     [rsp+24], rcx             # nl
    mov     [rsp+32], r8              # nm
    mov     [rsp+56], r9              # E

    # copy stack arguments into locals
    # A at rsp+144, B at rsp+152, F at rsp+160, C at rsp+168, D at rsp+176, G at rsp+184
    mov     rax, [rsp+144]
    mov     [rsp+40], rax             # A
    mov     rax, [rsp+152]
    mov     [rsp+48], rax             # B
    mov     rax, [rsp+160]
    mov     [rsp+64], rax             # F
    mov     rax, [rsp+168]
    mov     [rsp+72], rax             # C
    mov     rax, [rsp+176]
    mov     [rsp+80], rax             # D
    mov     rax, [rsp+184]
    mov     [rsp+88], rax             # G

    # ---- Phase 1: E = A * B ----
    mov     rdi, [rsp+0]              # rows = ni
    mov     rsi, [rsp+8]              # cols = nj
    mov     rdx, [rsp+16]             # K = nk
    mov     r9,  [rsp+56]             # dst = E
    mov     r10, [rsp+40]             # src1 = A
    mov     r8,  [rsp+48]             # src2 = B
    MMKERNEL

    # ---- Phase 2: F = C * D ----
    mov     rdi, [rsp+8]              # rows = nj
    mov     rsi, [rsp+24]             # cols = nl
    mov     rdx, [rsp+32]             # K = nm
    mov     r9,  [rsp+64]             # dst = F
    mov     r10, [rsp+72]             # src1 = C
    mov     r8,  [rsp+80]             # src2 = D
    MMKERNEL

    # ---- Phase 3: G = E * F ----
    mov     rdi, [rsp+0]              # rows = ni
    mov     rsi, [rsp+24]             # cols = nl
    mov     rdx, [rsp+8]              # K = nj
    mov     r9,  [rsp+88]             # dst = G
    mov     r10, [rsp+56]             # src1 = E
    mov     r8,  [rsp+64]             # src2 = F
    MMKERNEL

    add     rsp, 96
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    vzeroupper
    ret

    .size   mm3, . - mm3
