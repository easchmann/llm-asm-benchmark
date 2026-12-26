# -----------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A B) (C D):
#   F = C*D  (nj x nl),  E = A*B  (ni x nj),  G = E*F  (ni x nl)
# E and F are used as scratch space.
#
# Based on axpy-style rank-1 updates:
#   F[j][:]  += C[j][m] * D[m][:]     (outer j, inner m)
#   E[i][:]  += A[i][k] * B[k][:]     (outer i, inner k)
#   G[i][:]  += E[i][j] * F[j][:]     (outer i, inner j)
# ---------------------------------------------------------------------------

    .text
    .globl mm3
    .type mm3, @function
    .p2align 4

# ---------------------------------------------------------------------------
# Row update kernel:  dst[i] += a * src[i],  i = 0 .. count-1
# Inputs : %r10 = dst row, %r11 = src row, %xmm0 = a (low 64 bits), %rcx = count
# Clobbers: %r10, %r11, %rcx, xmm0-xmm4 / ymm0-ymm4
# ---------------------------------------------------------------------------

.macro AXPY_SSE
    unpcklpd %xmm0, %xmm0          # broadcast scalar to both lanes
.Ls4_\@:
    cmp    $4, %rcx
    jl     .Ls2_\@
    movupd    (%r11), %xmm1
    movupd  16(%r11), %xmm2
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    movupd    (%r10), %xmm3
    movupd  16(%r10), %xmm4
    addpd   %xmm1, %xmm3
    addpd   %xmm2, %xmm4
    movupd  %xmm3,    (%r10)
    movupd  %xmm4,  16(%r10)
    add $32, %r10
    add $32, %r11
    sub $4, %rcx
    jmp .Ls4_\@
.Ls2_\@:
    cmp    $2, %rcx
    jl     .Lsr_\@
    movupd  (%r11), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  (%r10), %xmm3
    addpd   %xmm1, %xmm3
    movupd  %xmm3,  (%r10)
    add $16, %r10
    add $16, %r11
    sub $2, %rcx
    jmp .Ls2_\@
.Lsr_\@:
    test   %rcx, %rcx
    jz     .Lsx_\@
    movsd   (%r11), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r10), %xmm1
    movsd   %xmm1,  (%r10)
.Lsx_\@:
.endm

.macro AXPY_AVX
    vbroadcastsd %xmm0, %ymm0
.Lv8_\@:
    cmp    $8, %rcx
    jl     .Lv4_\@
    vmovupd    (%r11), %ymm1
    vmovupd  32(%r11), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd    (%r10), %ymm3
    vmovupd  32(%r10), %ymm4
    vaddpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm3,    (%r10)
    vmovupd %ymm4,  32(%r10)
    add $64, %r10
    add $64, %r11
    sub $8, %rcx
    jmp .Lv8_\@
.Lv4_\@:
    cmp    $4, %rcx
    jl     .Lvr_\@
    vmovupd  (%r11), %ymm1
    vmulpd   %ymm0, %ymm1, %ymm1
    vmovupd  (%r10), %ymm3
    vaddpd   %ymm1, %ymm3, %ymm3
    vmovupd  %ymm3,  (%r10)
    add $32, %r10
    add $32, %r11
    sub $4, %rcx
    jmp .Lv4_\@
.Lvr_\@:
    test   %rcx, %rcx
    jz     .Lvx_\@
.Lvs_\@:
    vmovsd   (%r11), %xmm1
    vmulsd   %xmm0, %xmm1, %xmm1
    vaddsd   (%r10), %xmm1, %xmm1
    vmovsd   %xmm1,  (%r10)
    add $8, %r10
    add $8, %r11
    dec %rcx
    jnz .Lvs_\@
.Lvx_\@:
.endm

# Dispatch: flag at 64(%rsp) selects AVX vs SSE2 kernel
.macro AXPY
    cmpl $0, 64(%rsp)
    jne  .Lad_avx_\@
    AXPY_SSE
    jmp  .Lad_end_\@
.Lad_avx_\@:
    AXPY_AVX
.Lad_end_\@:
.endm

# ---------------------------------------------------------------------------
mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $72, %rsp

    # Local frame (offsets from %rsp after sub):
    #   0: ni   8: nj  16: nk  24: nl  32: nm
    #  40: F    48: G  64: avx flag
    # Incoming stack args: A@128 B@136 F@144 C@152 D@160 G@168

    mov %rdi, 0(%rsp)              # ni
    mov %rsi, 8(%rsp)              # nj
    mov %rdx, 16(%rsp)             # nk
    mov %rcx, 24(%rsp)             # nl
    mov %r8, 32(%rsp)              # nm
    mov %r9, %r15                  # E

    # ---- runtime detection of AVX (with OSXSAVE / XCR0 checks) ----
    mov  $1, %eax
    cpuid
    and  $0x18000000, %ecx         # OSXSAVE (27) | AVX (28)
    cmp  $0x18000000, %ecx
    jne  .Lno_avx
    xor  %ecx, %ecx
    xgetbv
    and  $0x6, %eax                # XMM (1) | YMM (2) state enabled
    cmp  $0x6, %eax
    jne  .Lno_avx
    movl $1, 64(%rsp)
    jmp  .Lavx_done
.Lno_avx:
    movl $0, 64(%rsp)
.Lavx_done:

    mov 128(%rsp), %rbx            # A
    mov 136(%rsp), %r12            # B
    mov 152(%rsp), %r14            # C
    mov 160(%rsp), %r13            # D
    mov 144(%rsp), %rax
    mov %rax, 40(%rsp)             # F
    mov 168(%rsp), %rax
    mov %rax, 48(%rsp)             # G

    # ================= F = C * D  (nj x nl) =================
    # Zero F
    mov 8(%rsp), %rax              # nj
    imulq 24(%rsp), %rax           # * nl
    mov 40(%rsp), %rdi             # F
    mov %rax, %rcx
    xor %eax, %eax
    rep stosq

    mov 8(%rsp), %rsi              # nj  (outer limit)
    mov 32(%rsp), %r8              # nm  (inner limit)
    mov 24(%rsp), %rdx             # nl
    xor %r9d, %r9d                 # j
.Lcd_outer:
    cmp %rsi, %r9
    jge .Lcd_done
    mov %r9, %rax
    imul %rdx, %rax
    add 40(%rsp), %rax
    mov %rax, %rbp                 # F row j
    xor %edi, %edi                 # m
.Lcd_inner:
    cmp %r8, %rdi
    jge .Lcd_next
    mov %r9, %rax
    imul %r8, %rax                 # j * nm
    add %rdi, %rax                 # + m
    movsd (%r14,%rax,8), %xmm0     # C[j][m]
    mov %rdi, %rax
    imul %rdx, %rax                # m * nl
    lea (%r13,%rax,8), %r11        # D row m
    mov %rbp, %r10
    mov %rdx, %rcx                 # n = nl
    AXPY                           # F[j][:] += C[j][m] * D[m][:]
    inc %rdi
    jmp .Lcd_inner
.Lcd_next:
    inc %r9
    jmp .Lcd_outer
.Lcd_done:

    # ================= E = A * B  (ni x nj) =================
    # Zero E
    mov 0(%rsp), %rax              # ni
    imulq 8(%rsp), %rax            # * nj
    mov %r15, %rdi                 # E
    mov %rax, %rcx
    xor %eax, %eax
    rep stosq

    mov 0(%rsp), %rsi              # ni  (outer limit)
    mov 16(%rsp), %r8              # nk  (inner limit)
    mov 8(%rsp), %rdx              # nj
    xor %r9d, %r9d                 # i
.Lab_outer:
    cmp %rsi, %r9
    jge .Lab_done
    mov %rdx, %rax
    imul %r9, %rax                 # i * nj
    lea (%r15,%rax,8), %rbp        # E row i
    xor %edi, %edi                 # k
.Lab_inner:
    cmp %r8, %rdi
    jge .Lab_next
    mov %r9, %rax
    imul %r8, %rax                 # i * nk
    add %rdi, %rax                 # + k
    movsd (%rbx,%rax,8), %xmm0     # A[i][k]
    mov %rdi, %rax
    imul %rdx, %rax                # k * nj
    lea (%r12,%rax,8), %r11        # B row k
    mov %rbp, %r10
    mov %rdx, %rcx                 # n = nj
    AXPY                           # E[i][:] += A[i][k] * B[k][:]
    inc %rdi
    jmp .Lab_inner
.Lab_next:
    inc %r9
    jmp .Lab_outer
.Lab_done:

    # ================= G = E * F  (ni x nl) =================
    # Zero G
    mov 0(%rsp), %rax              # ni
    imulq 24(%rsp), %rax           # * nl
    mov 48(%rsp), %rdi             # G
    mov %rax, %rcx
    xor %eax, %eax
    rep stosq

    mov 0(%rsp), %rsi              # ni  (outer limit)
    mov 8(%rsp), %r8               # nj  (inner limit)
    mov 24(%rsp), %rdx             # nl
    xor %r9d, %r9d                 # i
.Lef_outer:
    cmp %rsi, %r9
    jge .Lef_done
    mov %r9, %rax
    imul %rdx, %rax                # i * nl
    add 48(%rsp), %rax
    mov %rax, %rbp                 # G row i
    xor %edi, %edi                 # j
.Lef_inner:
    cmp %r8, %rdi
    jge .Lef_next
    mov %r9, %rax
    imul %r8, %rax                 # i * nj
    add %rdi, %rax                 # + j
    movsd (%r15,%rax,8), %xmm0     # E[i][j]
    mov %rdi, %rax
    imul %rdx, %rax                # j * nl
    add 40(%rsp), %rax
    mov %rax, %r11                 # F row j
    mov %rbp, %r10
    mov %rdx, %rcx                 # n = nl
    AXPY                           # G[i][:] += E[i][j] * F[j][:]
    inc %rdi
    jmp .Lef_inner
.Lef_next:
    inc %r9
    jmp .Lef_outer
.Lef_done:

    # ---------------- epilogue ----------------
    cmpl $0, 64(%rsp)
    je   .Lclean
    vzeroupper                     # avoid AVX<->SSE transition penalties
.Lclean:
    add $72, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm3, .-mm3
