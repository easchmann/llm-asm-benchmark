.globl lower_bound
.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

lower_bound:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %r14          # q
    movq %rcx, %rbx          # keys
    movq %r8,  %rbp          # idx

    # Load sorted[0] and sorted[n-1] once
    movq (%r13), %r15        # sorted[0]
    movq -8(%r13,%r12,8), %r11   # sorted[n-1]

    xorq %rcx, %rcx          # i = 0

.Lkey_loop:
    cmpq %r14, %rcx
    jae .Ldone

    movq (%rbx,%rcx,8), %rax   # key

    # if key <= sorted[0] -> idx = 0
    cmpq %r15, %rax
    jle .Lstore_zero

    # if key > sorted[n-1] -> idx = n
    cmpq %r11, %rax
    jg  .Lstore_n

    # binary search in [0, n-1]
    xorq %rdx, %rdx          # lo = 0
    movq %r12, %rdi          # hi = n-1 (actually loop handles hi inclusive)
    decq %rdi                # hi = n-1

.Lbinary:
    cmpq %rdx, %rdi
    jle .Lfound_lo

    # mid = (lo + hi) / 2  (avoid overflow: mid = lo + (hi-lo)/2)
    movq %rdi, %r8
    subq %rdx, %r8
    shrq %r8                 # (hi-lo)/2
    addq %rdx, %r8           # mid = lo + ...

    leaq (%r13,%r8,8), %r9   # &sorted[mid]
    movq (%r9), %r9          # sorted[mid]

    cmpq %rax, %r9
    jl  .Lgo_right

    # sorted[mid] >= key -> hi = mid
    movq %r8, %rdi
    jmp .Lbinary

.Lgo_right:
    # sorted[mid] < key -> lo = mid+1
    leaq 1(%r8), %rdx
    jmp .Lbinary

.Lfound_lo:
    movq %rdx, %rax
    jmp .Lstore

.Lstore_zero:
    xorq %rax, %rax
    jmp .Lstore

.Lstore_n:
    movq %r12, %rax

.Lstore:
    movq %rax, (%rbp,%rcx,8)
    incq %rcx
    jmp .Lkey_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
