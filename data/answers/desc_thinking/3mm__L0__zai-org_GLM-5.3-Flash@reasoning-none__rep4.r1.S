# mm3: computes E = A*B (ni x nj), F = C*D (nj x nl), then G = E*F (ni x nl).
# Row-major double matrices. E and F are overwritten as scratch, G is written.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI (Linux), leaf function.
# Uses only SSE2/AVX/AVX2-class and FMA(3) instructions (no AVX-512).
#
# Strategy: a single inlined 4x8 (fallback 4x4, fallback scalar) register
# blocked matrix multiply that is jumped to three times via a small
# dispatch loop carrying its parameters in a stack table (no calls).
#
# The column-tile walk (state in S_J8) is re-executed for EVERY group of
# 4 rows and for EVERY remaining single row; therefore S_J8 is reset to 0
# each time .Lrowgrp is entered.  (Initializing it only once per matmul
# would leave later row groups / tail rows with an exhausted column walk:
# they would produce garbage and, for n >= 8, run tiles at column offset
# n*8, reading past the end of B and writing past the end of C.)

    .text
    .globl mm3
    .type  mm3, @function

# ---- parameter-block fields (one block per matmul) ----
    .set P_M,   0                 # m = rows of A / C
    .set P_N,   8                 # n = cols of B / C
    .set P_P,   16                # p = inner dimension
    .set P_A,   24                # A pointer
    .set P_B,   32                # B pointer
    .set P_C,   40                # C pointer
    .set BLKSZ, 48

# ---- stack frame slots (rsp-relative) ----
    .set S_CNT,  144              # remaining matmul blocks
    .set S_N8,   152              # n * 8 (row stride of B / C)
    .set S_ROWS, 160              # rows remaining in tail
    .set S_P8,   168              # p * 8 (row stride of A, k count)
    .set S_J8,   176              # current column byte offset
    .set S_T,    192              # tail column count
    .set S_WLK,  208              # B walker: B + j8 + c*8
    .set S_C8,   216              # stashed C row-group base

mm3:
    push %rbp
    mov  %rsp, %rbp
    sub  $224, %rsp

    # args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
    #       stack: 16(rbp)=A 24(rbp)=B 32(rbp)=F 40(rbp)=C 48(rbp)=D 56(rbp)=G

    # block 2 (offset 96): E = A(ni x nk) * B(nk x nj)
    mov  %rdi, 96+P_M(%rsp)
    mov  %rsi, 96+P_N(%rsp)
    mov  %rdx, 96+P_P(%rsp)
    mov  16(%rbp), %rax
    mov  %rax, 96+P_A(%rsp)
    mov  24(%rbp), %rax
    mov  %rax, 96+P_B(%rsp)
    mov  %r9,  96+P_C(%rsp)

    # block 1 (offset 48): F = C(nj x nm) * D(nm x nl)
    mov  %rsi, 48+P_M(%rsp)
    mov  %rcx, 48+P_N(%rsp)
    mov  %r8,  48+P_P(%rsp)
    mov  40(%rbp), %rax
    mov  %rax, 48+P_A(%rsp)
    mov  48(%rbp), %rax
    mov  %rax, 48+P_B(%rsp)
    mov  32(%rbp), %rax
    mov  %rax, 48+P_C(%rsp)

    # block 0 (offset 0): G = E(ni x nj) * F(nj x nl)
    mov  %rdi, P_M(%rsp)
    mov  %rcx, P_N(%rsp)
    mov  %rsi, P_P(%rsp)
    mov  %r9,  P_A(%rsp)
    mov  32(%rbp), %rax
    mov  %rax, P_B(%rsp)
    mov  56(%rbp), %rax
    mov  %rax, P_C(%rsp)

    movq $2, S_CNT(%rsp)          # run blocks 2,1,0 = E, F, G

.Ldispatch:
    mov  S_CNT(%rsp), %r10
    test %r10, %r10
    js   .Ldone
    imul $BLKSZ, %r10, %r10
    add  %rsp, %r10
    jmp  .Lmatmul
.Lnext:
    decq S_CNT(%rsp)
    jmp  .Ldispatch

.Ldone:
    vzeroupper
    leave
    ret

# =====================================================================
# Generic: C (m x n) = A (m x p) * B (p x n), C fully overwritten.
# r10 = parameter block.  Persistent: r10, r11 (rows left),
# rdi (current A row), r8 (current C row).
# =====================================================================
.Lmatmul:
    mov  P_N(%r10), %rax
    shl  $3, %rax
    mov  %rax, S_N8(%rsp)
    mov  P_P(%r10), %rax
    shl  $3, %rax
    mov  %rax, S_P8(%rsp)
    mov  P_A(%r10), %rdi
    mov  P_C(%r10), %r8
    mov  P_M(%r10), %r11

.Lrowgrp:
    movq $0, S_J8(%rsp)           # fresh column walk for this row group/row
    test %r11, %r11
    jz   .Lnext
    cmp  $4, %r11
    jl   .Lone

# ---------------- process a group of 4 rows ----------------
    mov  %r8, S_C8(%rsp)
    mov  S_N8(%rsp), %rax
    cmp  $64, %rax
    jb   .Lg4p2
.Lg4p1:                           # 8-column tiles (4 rows x 8 cols)
    mov  P_B(%r10), %r8
    add  S_J8(%rsp), %r8          # B row-0 tile pointer (walks by n8 per k)
    vxorpd %ymm0, %ymm0, %ymm0
    vmovapd %ymm0, %ymm1
    vmovapd %ymm0, %ymm2
    vmovapd %ymm0, %ymm3
    vmovapd %ymm0, %ymm4
    vmovapd %ymm0, %ymm5
    vmovapd %ymm0, %ymm6
    vmovapd %ymm0, %ymm7
    mov  S_P8(%rsp), %rdx
    lea  (%rdi,%rdx,1), %rcx      # A row 1 base
    lea  (%rdi,%rdx,2), %r9       # A row 2 base
    lea  (%rcx,%rdx,2), %rdx      # A row 3 base
    xor  %eax, %eax               # k8 = 0
.Lg4k:
    vmovupd (%r8), %ymm8          # B[k][j..j+3]
    vmovupd 32(%r8), %ymm9        # B[k][j+4..j+7]
    add  S_N8(%rsp), %r8          # next B row
    vbroadcastsd (%rdi,%rax,1), %ymm10   # A[i+0][k]
    vfmadd231pd %ymm8, %ymm10, %ymm0
    vfmadd231pd %ymm9, %ymm10, %ymm1
    vbroadcastsd (%rcx,%rax,1), %ymm10   # A[i+1][k]
    vfmadd231pd %ymm8, %ymm10, %ymm2
    vfmadd231pd %ymm9, %ymm10, %ymm3
    vbroadcastsd (%r9,%rax,1), %ymm10    # A[i+2][k]
    vfmadd231pd %ymm8, %ymm10, %ymm4
    vfmadd231pd %ymm9, %ymm10, %ymm5
    vbroadcastsd (%rdx,%rax,1), %ymm10   # A[i+3][k]
    vfmadd231pd %ymm8, %ymm10, %ymm6
    vfmadd231pd %ymm9, %ymm10, %ymm7
    add  $8, %rax
    cmp  S_P8(%rsp), %rax
    jb   .Lg4k
    mov  S_C8(%rsp), %rdx
    mov  S_J8(%rsp), %rax
    add  %rax, %rdx               # C + row0 + j
    mov  S_N8(%rsp), %rcx
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm1, 32(%rdx)
    add  %rcx, %rdx
    vmovupd %ymm2, (%rdx)
    vmovupd %ymm3, 32(%rdx)
    add  %rcx, %rdx
    vmovupd %ymm4, (%rdx)
    vmovupd %ymm5, 32(%rdx)
    add  %rcx, %rdx
    vmovupd %ymm6, (%rdx)
    vmovupd %ymm7, 32(%rdx)
    addq $64, S_J8(%rsp)
    mov  S_N8(%rsp), %rax
    sub  $64, %rax
    cmp  %rax, S_J8(%rsp)         # another full 8-column tile?
    jbe  .Lg4p1
.Lg4p2:                           # one 4-column tile, if it fits
    mov  S_N8(%rsp), %rax
    sub  S_J8(%rsp), %rax
    cmp  $32, %rax
    jb   .Lg4tail
    mov  P_B(%r10), %rsi
    add  S_J8(%rsp), %rsi
    vxorpd %ymm0, %ymm0, %ymm0
    vmovapd %ymm0, %ymm1
    vmovapd %ymm0, %ymm2
    vmovapd %ymm0, %ymm3
    mov  S_P8(%rsp), %rdx
    lea  (%rdi,%rdx,1), %rcx
    lea  (%rdi,%rdx,2), %r9
    lea  (%rcx,%rdx,2), %rdx
    xor  %eax, %eax
.Lg4k2:
    vmovupd (%rsi), %ymm8
    add  S_N8(%rsp), %rsi
    vbroadcastsd (%rdi,%rax,1), %ymm10
    vfmadd231pd %ymm8, %ymm10, %ymm0
    vbroadcastsd (%rcx,%rax,1), %ymm10
    vfmadd231pd %ymm8, %ymm10, %ymm1
    vbroadcastsd (%r9,%rax,1), %ymm10
    vfmadd231pd %ymm8, %ymm10, %ymm2
    vbroadcastsd (%rdx,%rax,1), %ymm10
    vfmadd231pd %ymm8, %ymm10, %ymm3
    add  $8, %rax
    cmp  S_P8(%rsp), %rax
    jb   .Lg4k2
    mov  S_C8(%rsp), %rdx
    mov  S_J8(%rsp), %rax
    add  %rax, %rdx
    mov  S_N8(%rsp), %rcx
    vmovupd %ymm0, (%rdx)
    add  %rcx, %rdx
    vmovupd %ymm1, (%rdx)
    add  %rcx, %rdx
    vmovupd %ymm2, (%rdx)
    add  %rcx, %rdx
    vmovupd %ymm3, (%rdx)
    addq $32, S_J8(%rsp)
.Lg4tail:
    mov  S_C8(%rsp), %r8
    lea  .Lg4ret(%rip), %rcx
    mov  $4, %esi
    jmp  .Ltail
.Lg4ret:
    sub  $4, %r11
    jmp  .Lrowgrp

# ---------------- process one row at a time (row tail) ----------------
.Lone:
    mov  %r8, S_C8(%rsp)
    mov  S_N8(%rsp), %rax
    cmp  $64, %rax
    jb   .Ls1p2
.Ls1p1:                           # 8-column tiles (1 row x 8 cols)
    mov  P_B(%r10), %r8
    add  S_J8(%rsp), %r8
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    xor  %eax, %eax
.Ls1k:
    vmovupd (%r8), %ymm2
    vmovupd 32(%r8), %ymm3
    add  S_N8(%rsp), %r8
    vbroadcastsd (%rdi,%rax,1), %ymm4
    vfmadd231pd %ymm2, %ymm4, %ymm0
    vfmadd231pd %ymm3, %ymm4, %ymm1
    add  $8, %rax
    cmp  S_P8(%rsp), %rax
    jb   .Ls1k
    mov  S_C8(%rsp), %rdx
    mov  S_J8(%rsp), %rax
    add  %rax, %rdx
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm1, 32(%rdx)
    addq $64, S_J8(%rsp)
    mov  S_N8(%rsp), %rax
    sub  $64, %rax
    cmp  %rax, S_J8(%rsp)
    jbe  .Ls1p1
.Ls1p2:                           # one 4-column tile, if it fits
    mov  S_N8(%rsp), %rax
    sub  S_J8(%rsp), %rax
    cmp  $32, %rax
    jb   .Ls1tail
    mov  P_B(%r10), %rsi
    add  S_J8(%rsp), %rsi
    vxorpd %ymm0, %ymm0, %ymm0
    xor  %eax, %eax
.Ls1k4:
    vmovupd (%rsi), %ymm2
    add  S_N8(%rsp), %rsi
    vbroadcastsd (%rdi,%rax,1), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm0
    add  $8, %rax
    cmp  S_P8(%rsp), %rax
    jb   .Ls1k4
    mov  S_C8(%rsp), %rdx
    mov  S_J8(%rsp), %rax
    add  %rax, %rdx
    vmovupd %ymm0, (%rdx)
    addq $32, S_J8(%rsp)
.Ls1tail:
    mov  S_C8(%rsp), %r8
    lea  .Ls1ret(%rip), %rcx
    mov  $1, %esi
    jmp  .Ltail
.Ls1ret:
    dec  %r11
    jmp  .Lrowgrp

# ---------------- scalar tail: last (n mod 8) columns ----------------
# rdi = current A row, r8 = current C row, %rsi = number of rows,
# %rcx = continuation address.
.Ltail:
    mov  %rsi, S_ROWS(%rsp)
    mov  %rcx, %rsi               # continuation
    mov  S_N8(%rsp), %rax
    mov  S_J8(%rsp), %rcx
    sub  %rcx, %rax
    shr  $3, %rax                 # t = remaining columns
    mov  %rax, S_T(%rsp)
    test %rax, %rax
    jz   .Lt_z
.Lt_row:
    mov  S_T(%rsp), %rdx
    mov  S_J8(%rsp), %rax
    lea  (%r8,%rax,1), %r9        # C walker
    add  P_B(%r10), %rax
    mov  %rax, S_WLK(%rsp)        # B walker (column 0)
.Lt_col:
    vxorpd %xmm0, %xmm0, %xmm0
    mov  S_WLK(%rsp), %rcx
    xor  %eax, %eax
.Lt_k:
    vmovsd (%rdi,%rax,1), %xmm1   # A[i][k]
    vmovsd (%rcx), %xmm2          # B[k][j+c]
    vfmadd231sd %xmm2, %xmm1, %xmm0
    add  S_N8(%rsp), %rcx
    add  $8, %rax
    cmp  S_P8(%rsp), %rax
    jb   .Lt_k
    vmovsd %xmm0, (%r9)
    add  $8, %r9
    addq $8, S_WLK(%rsp)
    dec  %rdx
    jnz  .Lt_col
    add  S_P8(%rsp), %rdi         # next A row
    add  S_N8(%rsp), %r8          # next C row
    decq S_ROWS(%rsp)
    jnz  .Lt_row
    jmp  *%rsi
.Lt_z:                            # t == 0: just advance row pointers
    mov  S_ROWS(%rsp), %rcx
    imul S_P8(%rsp), %rcx
    add  %rcx, %rdi
    mov  S_ROWS(%rsp), %rcx
    imul S_N8(%rsp), %rcx
    add  %rcx, %r8
    jmp  *%rsi

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
