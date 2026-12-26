# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
#
# Register assignment (System V argument registers first):
#   %rdi = n           (kept for the whole call)
#   %rsi = sorted      (kept for the whole call)
#   %rdx = q           (decremented: queries remaining)
#   %rcx = keys        (advanced by one long per query)
#   %r8  = idx         (advanced by one long per query)
#   %r9  = current key (keys[t])
#   %r10 = lo
#   %r11 = hi
#   %rax = mid / scratch
#
# Only caller-saved and argument registers are used, so no callee-saved
# state needs to be preserved.

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
.Louter_loop:
    test    %rdx, %rdx          # any queries left?
    je      .Ldone

    xor     %r10d, %r10d        # lo = 0
    mov     %rdi, %r11          # hi = n
    mov     (%rcx), %r9         # key = keys[t]

.Linner_loop:
    cmp     %r11, %r10          # lo < hi ?
    jge     .Lstore

    mov     %r11, %rax          # mid = lo + (hi - lo) / 2
    sub     %r10, %rax
    shr     $1, %rax
    add     %r10, %rax          # (hi - lo) >= 0, so shr is fine

    cmp     %r9, (%rsi,%rax,8)  # sorted[mid] - key
    jl      .Llo_up             # sorted[mid] < key  ->  lo = mid + 1
    mov     %rax, %r11          # else               ->  hi = mid
    jmp     .Linner_loop

.Llo_up:
    lea     1(%rax), %r10       # lo = mid + 1
    jmp     .Linner_loop

.Lstore:
    mov     %r10, (%r8)         # idx[t] = lo
    add     $8, %r8             # advance idx
    add     $8, %rcx            # advance keys
    dec     %rdx                # --q
    jmp     .Louter_loop

.Ldone:
    ret

    .size   lower_bound, . - lower_bound
