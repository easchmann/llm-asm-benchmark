# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each t in [0, q):
#   lo = 0; hi = n;
#   while (lo < hi) { mid = lo + (hi - lo)/2;
#                     if (sorted[mid] < keys[t]) lo = mid+1; else hi = mid; }
#   idx[t] = lo;

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .align  16
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    xor     r9d, r9d                # t = 0
    test    rdx, rdx
    jle     .Ldone                  # q <= 0: nothing to do

.Louter:
    mov     r12, [rcx + r9*8]       # r12 = keys[t]
    xor     r10d, r10d              # lo = 0
    mov     r11, rdi                # hi = n

.Linner:
    cmp     r10, r11
    jae     .Lstore                 # while (lo < hi)

    # mid = lo + (hi - lo) / 2
    mov     rax, r11
    sub     rax, r10
    shr     rax, 1
    add     rax, r10                # rax = mid

    cmp     [rsi + rax*8], r12
    jge     .Lhi                    # sorted[mid] >= key  ->  hi = mid
    lea     r10, [rax + 1]          # sorted[mid] <  key  ->  lo = mid + 1
    jmp     .Linner

.Lhi:
    mov     r11, rax                # hi = mid
    jmp     .Linner

.Lstore:
    mov     [r8 + r9*8], r10        # idx[t] = lo
    inc     r9                      # t++
    cmp     r9, rdx
    jl      .Louter

.Ldone:
    ret
    .size   lower_bound, . - lower_bound

# section note for linking
    .section .note.GNU-stack,"",@progbits
