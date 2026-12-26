    .text
    .globl sort8
    .type sort8, @function
sort8:
    # %rdi = n, %rsi = a
    # n is a positive multiple of 8
    # Sort each group of 8 consecutive 64-bit elements in place
    
    movq    %rsi, %r8        # r8 = a
    movq    %rdi, %r9        # r9 = n
    shrq    $3, %r9          # r9 = n/8 = number of groups
    
    xorl    %r10d, %r10d     # group index g
    
.Lgroup_loop:
    cmpq    %r9, %r10
    jge     .Lsort8_done
    
    # base = a + g*8 (element offset)
    leaq    (%r8,%r10,8), %rax
    
    # Sort 8 elements at rax[0]..rax[7] using a simple sorting network
    # We use a bitonic sort or just a full comparison-exchange network for 8 elements.
    # A simple approach: use a sorting network with compare-exchange operations.
    
    # Load all 8 elements into registers
    movq    0*(%rax), %rcx    # a[0]
    movq    8*(%rax), %r11    # a[1]
    movq    16*(%rax), %r12   # a[2]
    movq    24*(%rax), %r13   # a[3]
    movq    32*(%rax), %r14   # a[4]
    movq    40*(%rax), %r15   # a[5]
    # We need 6 more registers, but we only have a few. Let's use a different approach.
    # Actually, let's just do a simple insertion sort in registers, or use the stack.
    # Or better: use a bitonic sort network that works on 8 elements with compare-exchange.
    
    # Since we have limited registers, let's use a different strategy:
    # We'll load pairs, compare-exchange, and store back, using a known sorting network.
    
    # Actually, let me just use a simple approach with fewer registers:
    # Load 4 elements, sort them pairwise, then merge.
    # Or just do the insertion sort more carefully.
    
    # Let me redo the insertion sort correctly:
    
    movl    $1, %ecx
.Lins_i:
    cmpl    $7, %ecx
    jge     .Lnext_group
    
    # key = arr[i]  (i is in ecx)
    movq    8*(%rax,%rcx,8), %r11
    
    # j = i - 1
    movq    %rcx, %rdx
    decq    %rdx
    
.Lins_inner:
    cmpq    $0, %rdx
    jl      .Lins_store
    # j >= 0, check if arr[j] > key
    movq    8*(%rax,%rdx,8), %r12
    cmpq    %r11, %r12
    jle     .Lins_store
    
    # arr[j+1] = arr[j]
    # offset for j+1 is (rdx+1)*8, offset for j is rdx*8
    addq    $1, %rdx
    movq    %r12, 8*(%rax,%rdx,8)
    decq    %rdx
    jmp     .Lins_inner
    
.Lins_store:
    # arr[j+1] = key
    # j is in rdx (could be -1 or >= 0)
    addq    $1, %rdx
    movq    %r11, 8*(%rax,%rdx,8)
    
    incq    %rcx
    jmp     .Lins_i
    
.Lnext_group:
    incq    %r10
    jmp     .Lgroup_loop
    
.Lsort8_done:
    ret

    .size sort8, .-sort8
