# ni_flattening(long n, const double *q, double *flat)
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses only SSE2 scalar double instructions (no AVX-512).

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    # %rdi = n, %rsi = q, %rdx = flat
    test    %rdi, %rdi
    je      .Ldone

    # %rcx = 7*(i+2), the double index of cell (i) within q; start at i=0 -> 14
    mov     $14, %ecx

.Lloop:
    # ---- d = |p[i+1] - p[i-1]| -------------------------------------------
    # pressure is element 4 of 7 -> byte offset 32 within a cell
    # cell i+1 is +7 element-indices -> +56 bytes; cell i-1 is -56 bytes
    movsd   88(%rsi,%rcx,8), %xmm0      # p[i+1]
    subsd   -24(%rsi,%rcx,8), %xmm0     # - p[i-1]
    andpd   .LABS(%rip), %xmm0          # |d|
    movapd  %xmm0, %xmm4                # xmm4 = d

    # ---- den1 = max(|p[i+2] - p[i-2]|, 1e-99) ----------------------------
    movsd   144(%rsi,%rcx,8), %xmm1     # p[i+2]
    subsd   -80(%rsi,%rcx,8), %xmm1     # - p[i-2]
    andpd   .LABS(%rip), %xmm1
    maxsd   .LSMALL(%rip), %xmm1        # floor at 1e-99

    # ---- b = d / den1 -----------------------------------------------------
    movapd  %xmm4, %xmm2
    divsd   %xmm1, %xmm2                # xmm2 = b

    # ---- z = d / (gamma_i * p_i) -----------------------------------------
    movsd   40(%rsi,%rcx,8), %xmm3      # gamma[i]
    mulsd   32(%rsi,%rcx,8), %xmm3      # * p[i]
    movapd  %xmm4, %xmm5
    divsd   %xmm3, %xmm5                # xmm5 = z

    # ---- branch on u[i+1] < u[i] -----------------------------------------
    # u is element 1 -> byte offset 8
    movsd   64(%rsi,%rcx,8), %xmm6      # u[i+1]
    comisd  8(%rsi,%rcx,8), %xmm6       # compare u[i+1] with u[i]
    jae     .Lone                       # u[i+1] >= u[i] -> flat = 1

    # ---- f1 = clamp((0.85 - b)/0.10, 0, 1) --------------------------------
    movsd   .L085(%rip), %xmm6
    subsd   %xmm2, %xmm6                # 0.85 - b
    divsd   .L010(%rip), %xmm6          # / 0.10
    minsd   .LONE(%rip), %xmm6          # upper clamp 1
    maxsd   .LZERO(%rip), %xmm6         # lower clamp 0

    # ---- f2 = min((0.75 - z)/0.50, 1) -------------------------------------
    movsd   .L075(%rip), %xmm1
    subsd   %xmm5, %xmm1                # 0.75 - z
    divsd   .L050(%rip), %xmm1          # / 0.50
    minsd   .LONE(%rip), %xmm1          # cap at 1

    # ---- flat = min(max(f1, f2), 1) ---------------------------------------
    maxsd   %xmm1, %xmm6
    minsd   .LONE(%rip), %xmm6
    jmp     .Lstore

.Lone:
    movsd   .LONE(%rip), %xmm6

.Lstore:
    movsd   %xmm6, (%rdx)
    add     $8, %rdx                    # next output element
    add     $7, %rcx                    # next cell (i+1) in q-space
    dec     %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.LABS:                              # abs mask for andpd (low lane used)
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
.LSMALL:
    .double 1e-99
    .double 0.0
.LONE:
    .double 1.0
    .double 1.0
.LZERO:
    .double 0.0
    .double 0.0
.L085:
    .double 0.85
    .double 0.0
.L075:
    .double 0.75
    .double 0.0
.L010:
    .double 0.10
    .double 0.0
.L050:
    .double 0.50
    .double 0.0
