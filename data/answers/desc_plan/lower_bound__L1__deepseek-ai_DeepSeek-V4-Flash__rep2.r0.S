    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64 calling convention:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# We use scalar binary search for each of the q keys.
# We process all queries in a simple loop; no batching is used
# because the search paths for different keys are independent.

lower_bound:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = sorted
    movq    %rcx, %r14          # r14 = keys
    movq    %r8,  %r15          # r15 = idx
    # rdx = q stays in rdx, but we will need a loop counter; use rbx

    xorl    %ebx, %ebx          # t = 0

.Louter_loop:
    cmpq    %rdx, %rbx          # t < q ?
    jae     .Ldone

    # Load key = keys[t]
    movq    (%r14,%rbx,8), %rax    # rax = key

    # Binary search: low = 0, high = n
    xorl    %ecx, %ecx          # low = 0
    movq    %r12, %rsi          # high = n (use rsi as high)

.Lbin_loop:
    cmpq    %rsi, %rcx          # low < high ?
    jae     .Lbin_done

    # mid = low + (high - low)/2  (avoid overflow)
    movq    %rsi, %rdi
    subq    %rcx, %rdi          # rdi = high - low
    shrq    $1, %rdi            # rdi = (high - low)/2
    addq    %rcx, %rdi          # rdi = mid

    # compare sorted[mid] < key ?
    movq    (%r13,%rdi,8), %r8  # r8 = sorted[mid]
    cmpq    %rax, %r8           # sorted[mid] < key ?
    jge     .Lgo_left

    # sorted[mid] < key  =>  low = mid + 1
    leaq    1(%rdi), %rcx       # low = mid + 1
    jmp     .Lbin_loop

.Lgo_left:
    # sorted[mid] >= key  =>  high = mid
    movq    %rdi, %rsi          # high = mid
    jmp     .Lbin_loop

.Lbin_done:
    # answer = low (in rcx)
    movq    %rcx, (%r15,%rbx,8) # idx[t] = low

    incq    %rbx                # t++
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
