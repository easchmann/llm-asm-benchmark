.globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdx, %rdx
    jle     .Ldone                 # if q <= 0, nothing to do

    xorq    %r9, %r9               # t = 0 (index into keys/idx)

.Lloop_keys:
    movq    $0, %r10               # lo = 0
    movq    %rdi, %r11             # hi = n

    movq    (%rcx, %r9, 8), %r12   # key = keys[t]

.Lloop_bin:
    cmpq    %r10, %r11
    jle     .Lfound                # lo >= hi, done

    leaq    (%r10, %r11), %r13
    shrq    $1, %r13               # mid = (lo + hi) / 2

    movq    (%rsi, %r13, 8), %r14  # val = sorted[mid]
    cmpq    %r12, %r14
    jl      .Lmove_lo              # if sorted[mid] < key -> go right
    movq    %r13, %r11             # hi = mid
    jmp     .Lloop_bin

.Lmove_lo:
    leaq    1(%r13), %r10          # lo = mid + 1
    jmp     .Lloop_bin

.Lfound:
    movq    %r10, (%r8, %r9, 8)    # idx[t] = lo

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lloop_keys

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    ret
