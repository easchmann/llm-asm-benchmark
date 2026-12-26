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
    
    # Sort 8 elements at rax[0]..rax[7] using insertion sort
    # for i = 1,2,...,7:
    #   key = arr[i]
    #   j = i-1
    #   while j >= 0 and arr[j] > key:
    #     arr[j+1] = arr[j]
    #     j--
    #   arr[j+1] = key
    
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
    cmpq    $-1, %rdx
    jae     .Lins_check
    # j < 0, exit
    jmp     .Lins_store
    
.Lins_check:
    # arr[j]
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
    # j is in rdx (could be -1)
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
