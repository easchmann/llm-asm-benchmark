.section .rodata
.align 16
.LC_0p5:
    .double 0.5
.LC_m0p1:
    .double -0.1
.LC_dblmax:
    .double 1.7976931348623157e+308
.LC_abs_mask128:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
.align 16
spark_shockdetect:
    # void spark_shockdetect(long n, const double *q, double tiny, long *shock)
    # %rdi = n, %rsi = q, %xmm0 = tiny, %rdx = shock

    mov     %rdi, %rcx            # %rcx = n (loop counter)
    test    %rcx, %rcx
    jle     .Lreturn              # if n <= 0 return (n>=1 per spec, but safe)

    # Load constants into XMM registers
    movsd   .LC_0p5(%rip), %xmm1      # 0.5
    movsd   .LC_m0p1(%rip), %xmm2     # -0.1
    movsd   .LC_dblmax(%rip), %xmm3   # DBL_MAX (low 64 bits)
    movapd  .LC_abs_mask128(%rip), %xmm4  # absolute value mask (128-bit)

    # tiny remains in %xmm0

    # Initialize pointers
    mov     %rsi, %r10            # %r10 = pointer to cell i-1 (starts at q, cell -1)
    mov     %rdx, %r11            # %r11 = shock output pointer

.Louter:
    # Initialize minp and minc to DBL_MAX
    movsd   %xmm3, %xmm5          # minp = DBL_MAX
    movsd   %xmm3, %xmm6          # minc = DBL_MAX

    # --- Process cell i-1 (at %r10) ---
    movsd   32(%r10), %xmm7       # pressure
    minsd   %xmm7, %xmm5          # minp = min(minp, p)
    movsd   0(%r10), %xmm8        # density
    movsd   40(%r10), %xmm9       # gamma
    maxsd   %xmm0, %xmm8          # max(r, tiny)
    mulsd   %xmm9, %xmm7          # gamma * p
    divsd   %xmm8, %xmm7
    sqrtsd  %xmm7, %xmm7          # sound speed
    minsd   %xmm7, %xmm6          # minc = min(minc, c)

    # --- Process cell i (at %r10 + 56) ---
    movsd   88(%r10), %xmm7       # pressure (56+32)
    minsd   %xmm7, %xmm5
    movsd   56(%r10), %xmm8       # density
    movsd   96(%r10), %xmm9       # gamma (56+40)
    maxsd   %xmm0, %xmm8
    mulsd   %xmm9, %xmm7
    divsd   %xmm8, %xmm7
    sqrtsd  %xmm7, %xmm7
    minsd   %xmm7, %xmm6

    # --- Process cell i+1 (at %r10 + 112) ---
    movsd   144(%r10), %xmm7      # pressure (112+32)
    minsd   %xmm7, %xmm5
    movsd   112(%r10), %xmm8      # density
    movsd   152(%r10), %xmm9      # gamma (112+40)
    maxsd   %xmm0, %xmm8
    mulsd   %xmm9, %xmm7
    divsd   %xmm8, %xmm7
    sqrtsd  %xmm7, %xmm7
    minsd   %xmm7, %xmm6

    # --- Compute divv = 0.5 * (velx_{i+1} - velx_{i-1}) ---
    movsd   8(%r10), %xmm7        # velx_{i-1}
    movsd   120(%r10), %xmm8      # velx_{i+1} (112+8)
    subsd   %xmm7, %xmm8          # velx_{i+1} - velx_{i-1}
    mulsd   %xmm1, %xmm8          # *0.5 -> divv in %xmm8

    # --- Compute gradp = 0.5 * |pres_{i+1} - pres_{i-1}| ---
    movsd   32(%r10), %xmm7       # pres_{i-1}
    movsd   144(%r10), %xmm9      # pres_{i+1}
    subsd   %xmm7, %xmm9          # pres_{i+1} - pres_{i-1}
    andpd   %xmm4, %xmm9          # absolute value (128-bit mask in %xmm4)
    mulsd   %xmm1, %xmm9          # *0.5 -> gradp in %xmm9

    # --- Condition 1: gradp >= 0.5 * minp ---
    mulsd   %xmm1, %xmm5          # %xmm5 = 0.5 * minp
    ucomisd %xmm5, %xmm9          # compare gradp (xmm9) with 0.5*minp (xmm5)
    setae   %al                   # %al = 1 if gradp >= 0.5*minp

    # --- Condition 2: -0.1 * minc >= divv ---
    mulsd   %xmm2, %xmm6          # %xmm6 = -0.1 * minc
    ucomisd %xmm6, %xmm8          # compare divv (xmm8) with -0.1*minc (xmm6)
    setbe   %dl                   # %dl = 1 if divv <= -0.1*minc

    # --- Combine conditions: shock[i] = (cond1 && cond2) ? 1 : 0 ---
    test    %dl, %dl
    jz      .Lstore_zero
    test    %al, %al
    jz      .Lstore_zero
    movq    $1, (%r11)
    jmp     .Lnext_iter

.Lstore_zero:
    movq    $0, (%r11)

.Lnext_iter:
    addq    $56, %r10             # advance to next cell i-1 (i.e., p_im1 += 56)
    addq    $8, %r11              # advance shock pointer
    decq    %rcx
    jnz     .Louter

.Lreturn:
    ret
