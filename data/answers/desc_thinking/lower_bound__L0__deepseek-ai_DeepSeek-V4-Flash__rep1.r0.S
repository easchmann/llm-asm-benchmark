    .text
    .globl lower_bound
    .type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// Arguments:
//   rdi = n
//   rsi = sorted
//   rdx = q
//   rcx = keys
//   r8  = idx
lower_bound:
    // Prologue
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Save registers we will use
    mov     %rdi, %r15          // n
    mov     %rsi, %r14          // sorted
    mov     %rdx, %r13          // q
    mov     %rcx, %r12          // keys
    mov     %r8,  %rbx          // idx

    xor     %r10, %r10          // t = 0
.Lloop_t:
    cmp     %r13, %r10
    jge     .Ldone

    // Load current key
    mov     (%r12,%r10,8), %r11 // key = keys[t]

    // Binary search initialization
    xor     %rax, %rax          // lo = 0
    mov     %r15, %rdx           // hi = n

.Lbinsearch:
    cmp     %rdx, %rax
    jge     .Lstore

    // mid = lo + (hi - lo) / 2
    mov     %rdx, %rcx
    sub     %rax, %rcx          // hi - lo
    shr     %rcx                // /2 (logical shift, positive)
    add     %rax, %rcx          // lo + diff/2 -> mid

    // if (sorted[mid] < key) lo = mid+1 else hi = mid
    mov     (%r14,%rcx,8), %r9  // sorted[mid]
    cmp     %r11, %r9
    jge     .Lset_hi
    lea     1(%rcx), %rax       // lo = mid + 1
    jmp     .Lbinsearch
.Lset_hi:
    mov     %rcx, %rdx          // hi = mid
    jmp     .Lbinsearch

.Lstore:
    mov     %rax, (%rbx,%r10,8) // idx[t] = lo
    inc     %r10
    jmp     .Lloop_t

.Ldone:
    // Epilogue
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size lower_bound, .-lower_bound
