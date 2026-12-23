.globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    test    rdx, rdx
    jle     .Ldone                 # if q <= 0, nothing to do

    xor     r9, r9                 # t = 0 (index into keys/idx)

.Lloop_keys:
    mov     r10, 0                 # lo = 0
    mov     r11, rdi               # hi = n

    # Load current key value
    mov     r12, [rcx + r9*8]      # key = keys[t]

.Lloop_bin:
    cmp     r11, r10
    jle     .Lfound                # lo >= hi, done

    lea     r13, [r10 + r11]
    shr     r13, 1                 # mid = (lo + hi) / 2

    mov     r14, [rsi + r13*8]     # val = sorted[mid]
    cmp     r14, r12
    jl      .Lmove_lo              # if sorted[mid] < key -> go right
    mov     r11, r13               # hi = mid
    jmp     .Lloop_bin

.Lmove_lo:
    lea     r10, [r13 + 1]         # lo = mid + 1
    jmp     .Lloop_bin

.Lfound:
    mov     [r8 + r9*8], r10       # idx[t] = lo

    inc     r9
    cmp     r9, rdx
    jl      .Lloop_keys

.Ldone:
    ret
