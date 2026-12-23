# jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit) for the inner stencil loops; scalar remainder handling.
#
# Element (i, j) lives at index i*n + j (row-major).
# Per timestep:
#   Phase 1: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
#            over interior 1 <= i, j <= n-2
#   Phase 2: A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
# Border rows/cols are never written.

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# ----------------------------------------------------------------------------
# Macro: one full interior sweep, computing dst = 5-point-stencil(src)
#   \src : register holding base pointer of source matrix
#   \dst : register holding base pointer of destination matrix
# Clobbers: rax, rcx, rsi, rdi, r11
# Uses (set up once by caller):
#   %r13 = n, %r14 = n*8 (byte stride), %r15 = -n*8, %ymm5 = broadcast 0.2
#
# Pointer discipline: at the top of each row iteration, %r11 points at
# src[i][1] and %rsi at dst[i][1].  The inner loops advance both pointers
# by 8*(n-2) bytes total (n-2 interior elements), leaving them at column
# n-1 of the current row.  Adding 16 bytes (2 elements) then places them
# at column 1 of the next row — NOT a full row stride, since the inner
# loops already consumed the interior columns.
# ----------------------------------------------------------------------------
.macro STENCIL_PASS src, dst
    mov     %r13, %rcx                  # rcx = number of interior rows = n-2
    sub     $2, %rcx
    lea     (\src,%r14), %r11           # r11 = &src[1][0]
    add     $8, %r11                    # r11 = &src[1][1]
    lea     (\dst,%r14), %rsi           # rsi = &dst[1][0]
    add     $8, %rsi                    # rsi = &dst[1][1]
1:                                      # --- row loop ---
    mov     %r13, %rax
    sub     $2, %rax                    # rax = number of interior cols = n-2
    mov     %rax, %rdi
    and     $-4, %rdi                   # rdi = count processed in 4-wide vectors
    je      3f                          # no full vector block -> scalar only
2:                                      # --- vector loop: 4 output doubles ---
    vmovupd -8(%r11), %ymm0             # src[i][j-1 .. j+2]
    vmovupd (%r11), %ymm1               # src[i][j   .. j+3]
    vmovupd 8(%r11), %ymm2              # src[i][j+1 .. j+4]
    vaddpd  %ymm1, %ymm0, %ymm0         # lane k: src[i][j+k-1] + src[i][j+k]
    vaddpd  %ymm2, %ymm0, %ymm0         # lane k: + src[i][j+k+1]
    vaddpd  (%r11,%r15), %ymm0, %ymm0   # + src[i-1][j .. j+3]
    vaddpd  (%r11,%r14), %ymm0, %ymm0   # + src[i+1][j .. j+3]
    vmulpd  %ymm5, %ymm0, %ymm0         # * 0.2
    vmovupd %ymm0, (%rsi)
    add     $32, %r11
    add     $32, %rsi
    sub     $4, %rdi
    jne     2b
3:                                      # --- scalar remainder (0..3 elements) ---
    mov     %r13, %rax
    sub     $2, %rax
    and     $3, %rax                    # remaining count
    je      5f
4:
    vmovsd  -8(%r11), %xmm0             # src[i][j-1]
    vmovsd  (%r11), %xmm1               # src[i][j]
    vmovsd  8(%r11), %xmm2              # src[i][j+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%r11,%r15), %xmm0, %xmm0   # + src[i-1][j]
    vaddsd  (%r11,%r14), %xmm0, %xmm0   # + src[i+1][j]
    vmulsd  %xmm5, %xmm0, %xmm0         # * 0.2 (low lane of ymm5)
    vmovsd  %xmm0, (%rsi)
    add     $8, %r11
    add     $8, %rsi
    dec     %rax
    jne     4b
5:
    add     $16, %r11                   # advance: col n-1 of row i -> col 1 of row i+1
    add     $16, %rsi                   # (row + 2 elements: n-2 consumed + 2 = n)
    dec     %rcx
    jne     1b
.endm

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                    # keep stack 16-byte aligned

    # Load arguments into callee-saved registers
    mov     %rdi, %rbp                  # tsteps countdown
    mov     %rsi, %r13                  # n
    mov     %rdx, %r12                  # A
    mov     %rcx, %rbx                  # B

    # Byte row stride = n * 8
    mov     %rsi, %r14
    shl     $3, %r14                    # r14 = n*8
    mov     %r14, %r15
    neg     %r15                        # r15 = -n*8 (for up-row addressing)

    # ymm5 = 0.2 broadcast in all lanes
    vmovapd .LC0(%rip), %ymm5

.Ltime_loop:
    STENCIL_PASS %r12, %rbx             # Phase 1: B = stencil(A)
    STENCIL_PASS %rbx, %r12             # Phase 2: A = stencil(B)
    dec     %rbp
    jne     .Ltime_loop

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d

# ----------------------------------------------------------------------------
    .section .rodata
    .balign 32
.LC0:
    .double 0.2, 0.2, 0.2, 0.2
