.text
.globl lower_bound
.p2align 4
lower_bound:
    # Arguments:
    # rdi: n
    # rsi: sorted
    # rdx: q
    # rcx: keys
    # r8:  idx

    # Check if q needs processing
    test rdx, rdx
    jz   .Ldone

.Lloop_keys:
    # Load key_t
    mov  rcx, r10
    mov  (r10), r11     # r11 = keys[t]
    
    # Binary search setup
    xor  eax, eax       # low = 0
    mov  rdi, r12       # high = n
    
    inc  rcx            # keys++
    
    cmp  rax, r12
    jge  .Lfound        # if n == 0

.Lloop_search:
    # while (high > low)
    cmp  rax, r12
    jge  .Lfound
    
    # mid = (low + high) / 2
    mov  r13, rax
    add  r13, r12
    shr  r13, 1
    
    # Load sorted[mid]
    mov  r14, r13
    shl  r14, 3
    add  r14, rsi
    mov  r14, (r14)     # r14 = sorted[mid]
    
    # if (sorted[mid] >= keys[t])
    cmp  r14, r11
    jge  .Lgo_left
    
    # else low = mid + 1
    lea  rax, [r13 + 1]
    jmp  .Lloop_search

.Lgo_left:
    # high = mid
    mov  r12, r13
    jmp  .Lloop_search

.Lfound:
    # Store result
    mov  (r8), rax
    add  r8, 8          # idx++
    
    # Decrement q counter and loop
    dec  rdx
    jnz  .Lloop_keys

.Ldone:
    ret
