# sort8(long n, long *a)
#   rdi = n  (positive multiple of 8)
#   rsi = a  (array of n int64_t, sorted in place in groups of 8)
#
# Strategy: load each group of 8 longs into eight GPRs, run the fixed
# 19-comparator sorting network register-to-register with branchless
# compare-exchange (mov + cmp + 2x cmovg), store the group back, and
# advance by 64 bytes.  No other functions are called; only scalar
# integer instructions are used (no AVX state, so no vzeroupper).
#
# Register map while the network runs:
#   v[0]=rax  v[1]=rcx  v[2]=rdx  v[3]=r8
#   v[4]=r9   v[5]=r10  v[6]=r11  v[7]=rbx
#   rbp = swap temporary, rsi = walking group pointer,
#   rdi = one-past-end pointer (never dereferenced).

    .text
    .globl  sort8
    .type   sort8, @function

# Branchless signed compare-exchange: if *lo > *hi, swap them.
# Clobbers rbp (temp) and reads flags from its own cmp (cmov leaves
# flags untouched, so both cmovs share the one comparison).
# Neither \lo nor \hi may be rbp.
.macro CE lo, hi
    movq    \lo, %rbp          # save old lo
    cmpq    \hi, \lo           # flags := lo - hi
    cmovg   \hi, \lo           # lo = min(lo, hi)   if lo > hi
    cmovg   %rbp, \hi          # hi = max(lo, hi)   if lo > hi
.endm

sort8:
    pushq   %rbx
    pushq   %rbp
    leaq    (%rsi,%rdi,8), %rdi    # rdi = a + n  (end pointer, bytes)
    cmpq    %rsi, %rdi
    jbe     .Ldone                 # safety: nothing to do if n <= 0

    .p2align 4
.Lloop:
    # ---- load group v[0..7] ----
    movq     0(%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    # ---- 19-comparator sorting network ----
    CE  %rax, %rcx           # {0,1}
    CE  %rdx, %r8            # {2,3}
    CE  %r9,  %r10           # {4,5}
    CE  %r11, %rbx           # {6,7}
    CE  %rax, %rdx           # {0,2}
    CE  %rcx, %r8            # {1,3}
    CE  %r9,  %r11           # {4,6}
    CE  %r10, %rbx           # {5,7}
    CE  %rcx, %rdx           # {1,2}
    CE  %r10, %r11           # {5,6}
    CE  %rax, %r9            # {0,4}
    CE  %r8,  %rbx           # {3,7}
    CE  %rcx, %r10           # {1,5}
    CE  %rdx, %r11           # {2,6}
    CE  %rcx, %r9            # {1,4}
    CE  %r8,  %r11           # {3,6}
    CE  %rdx, %r9            # {2,4}
    CE  %r8,  %r10           # {3,5}
    CE  %r8,  %r9            # {3,4}

    # ---- store group back ----
    movq    %rax,  0(%rsi)
    movq    %rcx,  8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi              # next group (8 longs = 64 bytes)
    cmpq    %rdi, %rsi
    jb      .Lloop

.Ldone:
    popq    %rbp
    popq    %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
