.globl lower_bound
.type lower_bound, @function
lower_bound:
    // rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    // Important: rdx is q, but we will use it as counter.
    // We also need to keep n somewhere; rdi will be overwritten by binary search,
    // so put n in some other register. Use r9 for n.

    movq %rdi, %r9          // r9 = n
    testq %rdx, %rdx
    jz .Ldone               // if q == 0, nothing to do

.Lloop_q:
    // rdx = remaining keys
    // rcx = next key pointer
    // r8 = next idx pointer

    movq (%rcx), %r10       // r10 = keys[t]
    movl $0, %r11d          // lo = 0
    movq %r9, %rax          // hi = n

.Lwhile:
    cmpq %rax, %r11         // compare lo, hi
    jge .Lstore             // lo >= hi -> done

    // mid = lo + ((hi - lo) >> 1)
    movq %rax, %r12
    subq %r11, %r12         // r12 = hi - lo
    shrq $1, %r12           // r12 >>= 1 (logical; hi>=lo so fine)
    addq %r11, %r12         // r12 = mid

    // compare sorted[mid] with key
    movq (%rsi, %r12, 8), %r13   // r13 = sorted[mid]
    cmpq %r10, %r13
    jl .Lset_lo             // if sorted[mid] < key, go to lo = mid+1

    // else: hi = mid
    movq %r12, %rax
    jmp .Lwhile

.Lset_lo:
    leaq 1(%r12), %r11      // lo = mid + 1
    jmp .Lwhile

.Lstore:
    movq %r11, (%r8)        // idx[t] = lo
    addq $8, %rcx           // keys++
    addq $8, %r8            // idx++
    decq %rdx
    jnz .Lloop_q

.Ldone:
    ret
.size lower_bound, .-lower_bound
