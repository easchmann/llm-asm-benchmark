# mm3(long ni, long nj, long nk, long nl, long nm,
#     double *E, const double *A, const double *B,
#     double *F, const double *C, const double *D, double *G)
#
# Computes: E = A(ni x nk) * B(nk x nj)
#           F = C(nj x nm) * D(nm x nl)
#           G = E(ni x nj) * F(nj x nl)
# Row-major, AT&T syntax, GNU as, System V x86-64 Linux.
# Uses only AVX (no FMA, no AVX-512).

    .text
    .globl mm3
    .p2align 4

# ---------------------------------------------------------------
# Macro: triple-nested multiply-accumulate for one matrix product.
#   MM <out ptr>, <A ptr>, <B ptr>, <NI reg>, <NJ reg>, <NK reg>
# Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, rbp, ymm0-3, ymm15
# Preserves: the \NI/\NJ/\NK count registers and the stack frame layout
#   (it temporarily pushes/pops one slot).
# Register plan inside macro:
#   r9  = current output row pointer      (+= row stride per i)
#   r11 = current A row pointer           (+= 8 per k, ends at next row)
#   r8  = current B row pointer
#   rdi = bytes per output/B row  = NJ*8
#   rsi = NJ copy
#   r10 = i countdown
#   rdx = k countdown
#   rcx = byte offset within a row
#   rax = byte limit of the 32-byte vector portion of a row
#   ymm15 = 0.0 vector (zeroing rows)
#   ymm0 = broadcast A[i][k], ymm1/ymm2/ymm3 = temporaries
# ---------------------------------------------------------------
.macro MM PO, PA, PB, NI, NJ, NK
    mov     \PO, %r9                # output base
    mov     \PA, %r11               # A base (becomes current A row ptr)
    mov     \PB, %r8                # B base
    mov     \NJ, %rsi               # NJ
    mov     %rsi, %rdi
    sal     $3, %rdi                # rdi = bytes per B/out row
    push    %r8                     # keep B base on the stack
    mov     \NI, %r10               # i countdown

.Li\@:
    # ---- zero output row [r9, r9+rdi) ----
    mov     %rdi, %rax
    and     $-32, %rax              # length of 32-byte-aligned portion
    xor     %ecx, %ecx
.Lzv\@:
    cmp     %rax, %rcx
    jae     .Lzt\@
    vmovupd %ymm15, (%r9,%rcx)
    add     $32, %rcx
    jmp     .Lzv\@
.Lzt\@:
    cmp     %rdi, %rcx
    jae     .Lzk\@
    vmovsd  %xmm15, (%r9,%rcx)      # 8-byte tail stores (< 4 doubles)
    add     $8, %rcx
    jmp     .Lzt\@

    # ---- k loop: row_out += A[i][k] * B_row[k][:] ----
.Lzk\@:
    mov     (%rsp), %r8             # B row pointer for k = 0
    mov     \NK, %rdx               # k countdown
.Lk\@:
    vbroadcastsd (%r11), %ymm0      # a = A[i][k]
    mov     %rdi, %rax
    and     $-32, %rax
    xor     %ecx, %ecx
.Lv\@:
    cmp     %rax, %rcx
    jae     .Lvt\@
    vmovupd (%r9,%rcx), %ymm2       # accumulator (4 doubles)
    vmovupd (%r8,%rcx), %ymm1       # B[k][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rcx)
    add     $32, %rcx
    jmp     .Lv\@
.Lvt\@:
    cmp     %rdi, %rcx
    jae     .Lvd\@
    vmovsd  (%r9,%rcx), %xmm2       # scalar tail (remainder < 4 doubles)
    vmovsd  (%r8,%rcx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rcx)
    add     $8, %rcx
    jmp     .Lvt\@
.Lvd\@:
    add     %rdi, %r8               # next B row
    add     $8, %r11                # next A element; after nk steps this
                                    # is the start of A row i+1
    dec     %rdx
    jnz     .Lk\@
    add     %rdi, %r9               # next output row
    dec     %r10
    jnz     .Li\@
    add     $8, %rsp                # discard saved B base
.endm

# ---------------------------------------------------------------
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    # Sizes: keep them in callee-saved registers so every pass sees them.
    mov     %rdi, %rbx              # ni
    mov     %rsi, %r12              # nj
    mov     %rdx, %r13              # nk
    mov     %rcx, %r14              # nl
    mov     %r8,  %r15              # nm

    # E (6th argument, in %r9) goes into our local frame at 0(%rsp).
    mov     %r9, 0(%rsp)

    # Stack arguments (relative to %rsp after 6 pushes + 64):
    #   A = 120(%rsp), B = 128(%rsp), F = 136(%rsp),
    #   C = 144(%rsp), D = 152(%rsp), G = 160(%rsp)

    # E = A * B   (ni x nj)
    MM      0(%rsp), 120(%rsp), 128(%rsp), %rbx, %r12, %r13

    # F = C * D   (nj x nl)
    MM      136(%rsp), 144(%rsp), 152(%rsp), %r12, %r14, %r15

    # G = E * F   (ni x nl)
    MM      160(%rsp), 0(%rsp), 136(%rsp), %rbx, %r14, %r12

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .type mm3, @function
    .size mm3, .-mm3
